import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/digit_normalizer.dart';
import '../../core/matching_engine.dart';
import '../../models/bond.dart';
import '../../services/document_cropper_service.dart';
import '../../services/gemini_ocr_service.dart';
import '../../services/locale_service.dart';
import '../../services/theme_service.dart';
import '../../services/wallet_service.dart';
import 'batch_scanner_tray.dart';
import 'preview_edit_modal.dart';

enum ScanMode { single, batch }

/// Real-time camera scanner with guided document bounding box overlay,
/// Google ML Kit OCR text recognition (Devanagari & Latin),
/// high-resolution photo capture, gallery image upload, and digit normalization.
class ScannerScreen extends StatefulWidget {
  final WalletService widgetWalletService;
  final MatchingEngine matchingEngine;

  /// Auto-launch Google ML Kit Document Scanner immediately on open
  /// so the user gets live contour detection, auto-crop, perspective straightening,
  /// and multi-bond batch scanning (like native phone camera Document Mode).
  final bool autoLaunchDocScanner;

  const ScannerScreen({
    super.key,
    required WalletService walletService,
    required this.matchingEngine,
    this.autoLaunchDocScanner = false,
  }) : widgetWalletService = walletService;

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> with WidgetsBindingObserver {
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  int _selectedCameraIndex = 0;
  bool _isTorchOn = false;
  bool _isCameraInitialized = false;
  bool _isProcessingFrame = false;
  bool _isAnalyzingImage = false;
  bool _isPickingImage = false;
  String? _cameraErrorMessage;

  ScanMode _currentMode = ScanMode.single;
  late final TextRecognizer _devanagariRecognizer;
  late final TextRecognizer _latinRecognizer;
  final ImagePicker _imagePicker = ImagePicker();
  final GeminiOcrService _geminiOcr = GeminiOcrService();
  final LocaleService _locale = LocaleService();
  final ThemeService _theme = ThemeService();

  // Batch Mode state
  final List<Bond> _batchCapturedBonds = [];
  final Set<String> _batchCapturedSerials = {};

  // Detection feedback throttle
  DateTime? _lastDetectionTime;
  String? _lastDetectedSerial;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Initialize ML Kit Text Recognizers:
    // Devanagiri model handles Bengali/Indic script and digits (০-৯)
    // Latin model handles English digits (0-9) and series prefixes (KA, KH)
    _devanagariRecognizer = TextRecognizer(script: TextRecognitionScript.devanagiri);
    _latinRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    if (widget.autoLaunchDocScanner) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scanWithDocumentScanner(closeOnCancel: true);
      });
    } else {
      _initializeCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraController?.dispose();
    _devanagariRecognizer.close();
    _latinRecognizer.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // If the user is currently picking a photo from the gallery, don't interfere with camera
    if (_isPickingImage) return;

    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }

    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _stopImageStream();
    } else if (state == AppLifecycleState.resumed) {
      if (!_isAnalyzingImage && !controller.value.isStreamingImages) {
        _startImageStream();
      }
    }
  }

  Future<void> _initializeCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras == null || _cameras!.isEmpty) {
        setState(() {
          _cameraErrorMessage = 'No camera found on this device.';
        });
        return;
      }

      final camera = _cameras![_selectedCameraIndex];
      _cameraController = CameraController(
        camera,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.nv21,
      );

      await _cameraController!.initialize();
      if (!mounted) return;

      setState(() {
        _isCameraInitialized = true;
        _cameraErrorMessage = null;
      });

      // Start live image stream for OCR
      _startImageStream();
    } catch (e) {
      setState(() {
        _cameraErrorMessage = 'Camera permission or initialization error: $e';
      });
    }
  }

  Future<void> _stopImageStream() async {
    try {
      final controller = _cameraController;
      if (controller != null &&
          controller.value.isInitialized &&
          controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
    } catch (_) {}
  }

  void _startImageStream() {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isStreamingImages) return;

    try {
      controller.startImageStream((CameraImage image) {
        if (_isProcessingFrame || _isAnalyzingImage || _isPickingImage) return;

        // Throttle processing: allow 2 to 3 frames per second to save battery
        final now = DateTime.now();
        if (_lastDetectionTime != null &&
            now.difference(_lastDetectionTime!).inMilliseconds < 400) {
          return;
        }

        _processCameraStreamImage(image);
      });
    } catch (_) {
      // If streaming fails on some hardware, manual capture & upload remain 100% active
    }
  }

  Future<void> _processCameraStreamImage(CameraImage image) async {
    _isProcessingFrame = true;
    try {
      final inputImage = _convertCameraImageToInputImage(image);
      if (inputImage == null) return;

      await _runOcrPipeline(inputImage, isLiveStream: true);
    } catch (_) {
      // Ignore transient frame recognition errors
    } finally {
      _isProcessingFrame = false;
    }
  }

  InputImage? _convertCameraImageToInputImage(CameraImage image) {
    if (_cameraController == null) return null;
    final camera = _cameras![_selectedCameraIndex];
    final sensorOrientation = camera.sensorOrientation;

    final rotation = InputImageRotationValue.fromRawValue(sensorOrientation) ??
        InputImageRotation.rotation0deg;
    final format = InputImageFormatValue.fromRawValue(image.format.raw) ??
        InputImageFormat.nv21;

    Uint8List allBytes;
    if (image.planes.length > 1) {
      final WriteBuffer allBytesBuffer = WriteBuffer();
      for (final plane in image.planes) {
        allBytesBuffer.putUint8List(plane.bytes);
      }
      allBytes = allBytesBuffer.done().buffer.asUint8List();
    } else {
      allBytes = image.planes.first.bytes;
    }

    return InputImage.fromBytes(
      bytes: allBytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: image.planes.first.bytesPerRow,
      ),
    );
  }

  /// Master OCR pipeline:
  /// 1. If the user opted into their own Gemini API key and is online, tries Gemini Vision FIRST.
  /// 2. Otherwise seamlessly uses 100% offline on-device ML Kit (Devanagari + Latin).
  Future<void> _runOcrPipeline(
    InputImage inputImage, {
    required bool isLiveStream,
    String? imagePath,
    bool skipAutoRotate = false,
  }) async {
    String rawTextDevanagari = '';
    String rawTextLatin = '';

    try {
      // 1. Fast on-device ML Kit layout read
      final devanagariResult = await _devanagariRecognizer.processImage(inputImage);
      rawTextDevanagari = devanagariResult.text;
      var scanned = DigitNormalizer.extractPrimaryBond(rawTextDevanagari);
      final allBlocks = <TextBlock>[...devanagariResult.blocks];

      // Only auto-rotate 180° for raw camera/gallery captures — NEVER for images
      // the user already straightened in the Document Scanner (prevents double-flip bug!).
      if (!isLiveStream && !skipAutoRotate && imagePath != null && File(imagePath).existsSync()) {
        bool isUpsideDown = false;
        final imgHeight = inputImage.metadata?.size.height ?? 0;

        for (final block in allBlocks) {
          final t = block.text;
          if (t.contains('গণপ্রজাতন্ত্রী') || t.contains('বাংলাদেশ')) {
            if (imgHeight > 0 && block.boundingBox.top > imgHeight * 0.55) {
              isUpsideDown = true;
              break;
            }
          }
        }

        if (isUpsideDown) {
          await DocumentCropperService().rotateImageFile(imagePath, 180);
          final rotatedInput = InputImage.fromFilePath(imagePath);
          final rotDevResult = await _devanagariRecognizer.processImage(rotatedInput);
          rawTextDevanagari = rotDevResult.text;
          scanned = DigitNormalizer.extractPrimaryBond(rawTextDevanagari);
          allBlocks
            ..clear()
            ..addAll(rotDevResult.blocks);
        }
      }

      // 2. Now that the bond is right-side-up, try Gemini Vision AI if user enabled it!
      if (!isLiveStream && imagePath != null && File(imagePath).existsSync() && _geminiOcr.isReady) {
        final aiResult = await _geminiOcr.extractBondFromFile(imagePath);
        if (aiResult != null) {
          _handleDetectedBond(
            aiResult.serial,
            aiResult.series,
            imagePath: imagePath,
            usedAi: true,
          );
          return;
        }
      }

      // 3. Offline ML Kit fallback: if no valid 7-digit serial, also try Latin model
      if (!scanned.isValid) {
        final latinResult = await _latinRecognizer.processImage(inputImage);
        rawTextLatin = latinResult.text;
        allBlocks.addAll(latinResult.blocks);
        final latinScanned = DigitNormalizer.extractPrimaryBond(rawTextLatin);

        if (latinScanned.isValid) {
          scanned = latinScanned;
        } else {
          // Combine both OCR texts
          final combined = '$rawTextDevanagari\n$rawTextLatin';
          scanned = DigitNormalizer.extractPrimaryBond(combined);
        }
      }

      // 3. Auto-Orientation / Inverted Rotation Check
      // If the image was captured upside-down (common when photographing documents flat),
      // or if OCR didn't find the serial because the note is inverted, rotate 180°
      if (imagePath != null && File(imagePath).existsSync()) {
        bool shouldTryRotate = false;

        // Check if Bengali header appears in the bottom half of the image
        for (final block in allBlocks) {
          final t = block.text;
          if (t.contains('গণপ্রজাতন্ত্রী') || t.contains('বাংলাদেশ') || t.contains('একশত')) {
            if (block.boundingBox.top > (inputImage.metadata?.size.height ?? 800) * 0.45) {
              shouldTryRotate = true;
              break;
            }
          }
        }

        if (!scanned.isValid || shouldTryRotate) {
          await DocumentCropperService().rotateImageFile(imagePath, 180);
          final rotatedInput = InputImage.fromFilePath(imagePath);
          final rotDevResult = await _devanagariRecognizer.processImage(rotatedInput);
          final rotScanned = DigitNormalizer.extractPrimaryBond(rotDevResult.text);

          if (rotScanned.isValid || (shouldTryRotate && rotDevResult.text.isNotEmpty)) {
            scanned = rotScanned;
            rawTextDevanagari = rotDevResult.text;
            allBlocks.clear();
            allBlocks.addAll(rotDevResult.blocks);
          } else {
            // Revert back if 180° rotation didn't help
            await DocumentCropperService().rotateImageFile(imagePath, 180);
          }
        }
      }

      // 4. Crop full prize bond document if from an uncropped camera/gallery image
      String? croppedDocumentPath = imagePath;
      if (imagePath != null && !imagePath.contains('document_scanner')) {
        try {
          croppedDocumentPath = await DocumentCropperService().cropFullBondDocument(
            originalImagePath: imagePath,
            textBlocks: allBlocks,
            viewfinderWidthFraction: 0.92,
            viewfinderHeightFraction: 0.52,
          );
        } catch (cropErr) {
          debugPrint('Document cropping error: $cropErr');
        }
      }

      if (scanned.isValid && scanned.serial != null) {
        _handleDetectedBond(scanned.serial!, scanned.series, imagePath: croppedDocumentPath);
      } else if (!isLiveStream) {
        // User explicitly tapped Capture or Picked from Gallery and no serial was found
        if (mounted) {
          _showNoSerialDetectedDialog(
            rawTextDevanagari.isNotEmpty ? rawTextDevanagari : rawTextLatin,
          );
        }
      }
    } catch (e) {
      if (!isLiveStream && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade800,
            content: Text('OCR Recognition error: $e'),
          ),
        );
      }
    }
  }

  void _handleDetectedBond(
    String serial,
    String? series, {
    String? imagePath,
    bool usedAi = false,
  }) async {
    _lastDetectionTime = DateTime.now();

    // Prevent duplicate scan if bond is already in the user's wallet
    if (widget.widgetWalletService.containsSerial(serial)) {
      if (mounted && _lastDetectedSerial != serial) {
        _lastDetectedSerial = serial;
        HapticFeedback.lightImpact();
        ScaffoldMessenger.of(context).removeCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFD4AF37),
            duration: const Duration(seconds: 2),
            content: Row(
              children: [
                const Icon(Icons.info_outline, color: Colors.black),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Bond $serial is already in your wallet!',
                    style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      return;
    }

    if (_currentMode == ScanMode.single) {
      // Pause stream temporarily to show preview confirmation modal
      _stopImageStream();
      HapticFeedback.mediumImpact();

      // If detected via live camera stream and no photo captured yet,
      // snap a high-res photo to isolate and attach the full prize bond document
      if (imagePath == null && _cameraController != null && _cameraController!.value.isInitialized) {
        try {
          final photo = await _cameraController!.takePicture();
          final photoInput = InputImage.fromFilePath(photo.path);
          final devanagari = await _devanagariRecognizer.processImage(photoInput);
          final latin = await _latinRecognizer.processImage(photoInput);
          imagePath = await DocumentCropperService().cropFullBondDocument(
            originalImagePath: photo.path,
            textBlocks: [...devanagari.blocks, ...latin.blocks],
            viewfinderWidthFraction: 0.92,
            viewfinderHeightFraction: 0.52,
          );
        } catch (_) {}
      }

      if (!mounted) return;
      _showSinglePreviewModal(
        serial: serial,
        series: series,
        imagePath: imagePath,
        usedAi: usedAi,
      );
    } else {
      // Batch Mode: continuous rapid capture (ignore duplicates)
      if (!_batchCapturedSerials.contains(serial) && !widget.widgetWalletService.containsSerial(serial)) {
        HapticFeedback.lightImpact();
        SystemSound.play(SystemSoundType.click);

        final bond = Bond(
          serialNumber: serial,
          seriesPrefix: series,
          imagePath: imagePath,
          batchId: 'BATCH_${DateTime.now().millisecondsSinceEpoch}',
        );

        setState(() {
          _batchCapturedSerials.add(serial);
          _batchCapturedBonds.add(bond);
          _lastDetectedSerial = serial;
        });
      }
    }
  }

  /// Helper to extract 7-digit serial number from an image file
  Future<String?> _extractSerialFromImage(InputImage inputImage) async {
    try {
      final devanagariResult = await _devanagariRecognizer.processImage(inputImage);
      var scanned = DigitNormalizer.extractPrimaryBond(devanagariResult.text);
      if (scanned.isValid && scanned.serial != null) {
        return scanned.serial;
      }
      final latinResult = await _latinRecognizer.processImage(inputImage);
      scanned = DigitNormalizer.extractPrimaryBond(latinResult.text);
      if (scanned.isValid && scanned.serial != null) {
        return scanned.serial;
      }
      final combined = '${devanagariResult.text}\n${latinResult.text}';
      scanned = DigitNormalizer.extractPrimaryBond(combined);
      if (scanned.isValid && scanned.serial != null) {
        return scanned.serial;
      }
    } catch (_) {}
    return null;
  }

  /// Native Google ML Kit Document Scanner:
  /// - Auto edge/contour detection (yellow/blue outline around prize bond)
  /// - Perspective straightening (deskew) for tilted photos
  /// - Background removal & contrast enhancement for crisp OCR
  /// - Multi-bond support: scan up to 20 prize bonds in one batch!
  Future<void> _scanWithDocumentScanner({bool closeOnCancel = false}) async {
    if (_isAnalyzingImage || _isPickingImage) return;

    setState(() {
      _isPickingImage = true;
      _isAnalyzingImage = true;
    });

    await _stopImageStream();

    DocumentScanner? scanner;
    try {
      final options = DocumentScannerOptions(
        documentFormat: DocumentFormat.jpeg,
        mode: ScannerMode.full,
        pageLimit: 20,
        isGalleryImport: true,
      );
      scanner = DocumentScanner(options: options);
      final result = await scanner.scanDocument();

      if (result.images.isEmpty) {
        if (closeOnCancel && mounted) {
          Navigator.of(context).pop();
        }
        return;
      }

      if (result.images.length == 1) {
        final scannedPath = result.images.first;
        final inputImage = InputImage.fromFilePath(scannedPath);
        await _runOcrPipeline(
          inputImage,
          isLiveStream: false,
          imagePath: scannedPath,
          skipAutoRotate: true,
        );
      } else {
        // Multi-bond batch from native Document Scanner!
        int duplicateCount = 0;
        int failedOcrCount = 0;
        final newBonds = <Bond>[];

        for (final scannedPath in result.images) {
          String? detectedSerial;
          String? detectedSeries;

          if (_geminiOcr.isReady) {
            final aiRes = await _geminiOcr.extractBondFromFile(scannedPath);
            if (aiRes != null) {
              detectedSerial = aiRes.serial;
              detectedSeries = aiRes.series;
            }
          }

          if (detectedSerial == null) {
            final inputImage = InputImage.fromFilePath(scannedPath);
            final devResult = await _devanagariRecognizer.processImage(inputImage);
            var scanned = DigitNormalizer.extractPrimaryBond(devResult.text);

            if (!scanned.isValid) {
              final latinResult = await _latinRecognizer.processImage(inputImage);
              scanned = DigitNormalizer.extractPrimaryBond(latinResult.text);
              if (!scanned.isValid) {
                scanned = DigitNormalizer.extractPrimaryBond('${devResult.text}\n${latinResult.text}');
              }
            }

            if (scanned.isValid && scanned.serial != null) {
              detectedSerial = scanned.serial;
              detectedSeries = scanned.series;
            }
          }

          if (detectedSerial != null) {
            if (widget.widgetWalletService.containsSerial(detectedSerial) ||
                newBonds.any((b) => b.serialNumber == detectedSerial)) {
              duplicateCount++;
            } else {
              newBonds.add(Bond(
                serialNumber: detectedSerial,
                seriesPrefix: detectedSeries,
                imagePath: scannedPath,
                batchId: 'DOC_SCAN_${DateTime.now().millisecondsSinceEpoch}',
                tags: ['Doc Scan'],
              ));
            }
          } else {
            failedOcrCount++;
          }
        }

        int addedCount = 0;
        if (newBonds.isNotEmpty) {
          addedCount = await widget.widgetWalletService.addBatch(newBonds);
        }

        if (mounted) {
          final messenger = ScaffoldMessenger.of(context);
          if (closeOnCancel) {
            Navigator.of(context).pop();
          }
          messenger.showSnackBar(
            SnackBar(
              backgroundColor: _theme.successColor,
              duration: const Duration(seconds: 4),
              content: Text(
                _locale.isBangla
                    ? '${DigitNormalizer.toBengaliDigits(result.images.length.toString())}টি ছবির মধ্যে ${DigitNormalizer.toBengaliDigits(addedCount.toString())}টি বন্ড যুক্ত হয়েছে'
                        '${duplicateCount > 0 ? " (${DigitNormalizer.toBengaliDigits(duplicateCount.toString())}টি ডুপ্লিকেট বাদ)" : ""}'
                        '${failedOcrCount > 0 ? " (${DigitNormalizer.toBengaliDigits(failedOcrCount.toString())}টি পড়া যায়নি)" : ""}'
                    : 'Added $addedCount bond(s) from ${result.images.length} scans'
                        '${duplicateCount > 0 ? " ($duplicateCount duplicate(s) skipped)" : ""}'
                        '${failedOcrCount > 0 ? " ($failedOcrCount unreadable)" : ""}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              ),
            ),
          );
        }
      }
    } on PlatformException catch (e) {
      if (e.code != 'OperationCancelled' && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: _theme.warningColor,
            content: Text(
              _locale.isBangla
                  ? 'ডকুমেন্ট স্ক্যানার চালু হয়নি। সাধারণ ক্যামেরা ব্যবহার করুন।'
                  : 'Document scanner unavailable. Using standard camera.',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        );
        if (!_isCameraInitialized) {
          await _initializeCamera();
        }
      } else if (closeOnCancel && mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: _theme.dangerColor,
            content: Text(
              _locale.isBangla ? 'স্ক্যানার ত্রুটি: $e' : 'Scanner error: $e',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        );
        if (!_isCameraInitialized) {
          await _initializeCamera();
        }
      }
    } finally {
      await scanner?.close();
      if (mounted) {
        setState(() {
          _isPickingImage = false;
          _isAnalyzingImage = false;
        });
        if (_isCameraInitialized) {
          _startImageStream();
        }
      }
    }
  }

  /// High-resolution in-camera document capture snapshot and OCR pipeline.
  Future<void> _captureAndScanPhoto() async {
    if (_isAnalyzingImage || _isPickingImage) return;

    try {
      setState(() {
        _isAnalyzingImage = true;
      });

      HapticFeedback.mediumImpact();
      await _stopImageStream();

      final photo = await _cameraController!.takePicture();
      final inputImage = InputImage.fromFilePath(photo.path);
      await _runOcrPipeline(inputImage, isLiveStream: false, imagePath: photo.path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade800,
            content: Text('Capture error: $e'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isAnalyzingImage = false;
        });
        _startImageStream();
      }
    }
  }

  /// Lets the user pick single or multiple prize bond photos from Gallery / Storage
  Future<void> _pickImageFromGallery() async {
    if (_isPickingImage) return;

    setState(() {
      _isPickingImage = true;
      _isAnalyzingImage = true;
    });

    // 1. Stop camera image stream first so camera hardware is idle while gallery is open
    await _stopImageStream();

    try {
      final pickedList = await _imagePicker.pickMultiImage(
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );

      if (pickedList.isEmpty) {
        // User cancelled gallery selection without picking any image
        if (mounted) {
          setState(() {
            _isPickingImage = false;
            _isAnalyzingImage = false;
          });
          _startImageStream();
        }
        return;
      }

      if (pickedList.length == 1) {
        // Single image selected: run OCR and show preview modal with photo preview
        final file = pickedList.first;
        final inputImage = InputImage.fromFilePath(file.path);
        await _runOcrPipeline(inputImage, isLiveStream: false, imagePath: file.path);
      } else {
        // Multiple images selected: process each and add to wallet
        int addedCount = 0;
        int duplicateCount = 0;
        int failedOcrCount = 0;
        final newBonds = <Bond>[];

        for (int i = 0; i < pickedList.length; i++) {
          final file = pickedList[i];
          String? detectedSerial;
          String? detectedSeries;
          final allBlocks = <TextBlock>[];

          if (_geminiOcr.isReady) {
            final aiRes = await _geminiOcr.extractBondFromFile(file.path);
            if (aiRes != null) {
              detectedSerial = aiRes.serial;
              detectedSeries = aiRes.series;
            }
          }

          if (detectedSerial == null) {
            final inputImage = InputImage.fromFilePath(file.path);
            final devanagariResult = await _devanagariRecognizer.processImage(inputImage);
            var scanned = DigitNormalizer.extractPrimaryBond(devanagariResult.text);
            allBlocks.addAll(devanagariResult.blocks);

            if (!scanned.isValid) {
              final latinResult = await _latinRecognizer.processImage(inputImage);
              allBlocks.addAll(latinResult.blocks);
              scanned = DigitNormalizer.extractPrimaryBond(latinResult.text);
              if (!scanned.isValid) {
                scanned = DigitNormalizer.extractPrimaryBond('${devanagariResult.text}\n${latinResult.text}');
              }
            }

            if (scanned.isValid && scanned.serial != null) {
              detectedSerial = scanned.serial;
              detectedSeries = scanned.series;
            }
          }

          if (detectedSerial != null) {
            if (widget.widgetWalletService.containsSerial(detectedSerial) ||
                newBonds.any((b) => b.serialNumber == detectedSerial)) {
              duplicateCount++;
            } else {
              String finalDocPath = file.path;
              try {
                finalDocPath = await DocumentCropperService().cropFullBondDocument(
                  originalImagePath: file.path,
                  textBlocks: allBlocks,
                );
              } catch (_) {}

              newBonds.add(Bond(
                serialNumber: detectedSerial,
                seriesPrefix: detectedSeries,
                imagePath: finalDocPath,
                batchId: 'MULTI_GALLERY_${DateTime.now().millisecondsSinceEpoch}',
                tags: ['Gallery Upload'],
              ));
            }
          } else {
            failedOcrCount++;
          }
        }

        if (newBonds.isNotEmpty) {
          addedCount = await widget.widgetWalletService.addBatch(newBonds);
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFF006A4E),
              duration: const Duration(seconds: 4),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.check_circle, color: Colors.white),
                      const SizedBox(width: 8),
                      Text(
                        'Added $addedCount bonds from ${pickedList.length} photos!',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  if (duplicateCount > 0 || failedOcrCount > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, left: 28),
                      child: Text(
                        '${duplicateCount > 0 ? "$duplicateCount duplicate(s) skipped. " : ""}${failedOcrCount > 0 ? "$failedOcrCount photo(s) had no readable number." : ""}',
                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    ),
                ],
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade800,
            content: Text('Could not open images: $e'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isPickingImage = false;
          _isAnalyzingImage = false;
        });
      }
    }
  }

  void _showNoSerialDetectedDialog(String rawOcrText) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF131D2A),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.search_off, color: Color(0xFFD4AF37), size: 28),
            SizedBox(width: 10),
            Text('Number Not Detected', style: TextStyle(color: Colors.white, fontSize: 18)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Could not clearly isolate the 7-digit serial number.\n\nTips for a successful scan:\n• Align the serial line (e.g. খ শ ০১২৮৭৪৪)\n• Ensure good lighting without flash glare\n• Keep the bond flat and in focus',
              style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
            ),
            if (rawOcrText.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('Text Detected:', style: TextStyle(color: Colors.white54, fontSize: 11)),
              Container(
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black38,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  rawOcrText.length > 100 ? '${rawOcrText.substring(0, 100)}...' : rawOcrText,
                  style: const TextStyle(color: Colors.white60, fontSize: 11, fontFamily: 'monospace'),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _openManualEntry();
            },
            child: const Text('Type Manually', style: TextStyle(color: Color(0xFF00FF66))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF006A4E),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              _pickImageFromGallery();
            },
            child: const Text('Pick Image'),
          ),
        ],
      ),
    );
  }

  void _showSinglePreviewModal({
    required String serial,
    String? series,
    String? imagePath,
    bool usedAi = false,
  }) async {
    await _stopImageStream();

    final result = await showModalBottomSheet<Bond>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => PreviewEditModal(
        initialSerial: serial,
        imagePath: imagePath,
        matchingEngine: widget.matchingEngine,
        walletService: widget.widgetWalletService,
        usedAi: usedAi,
      ),
    );

    if (result != null) {
      final added = await widget.widgetWalletService.addBond(
        serialNumber: result.serialNumber,
        seriesPrefix: result.seriesPrefix,
        imagePath: result.imagePath,
        tags: result.tags,
        notes: result.notes,
      );

      if (mounted) {
        if (added != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFF006A4E),
              content: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.white),
                  const SizedBox(width: 8),
                  Text('Bond ${result.displayName} saved to wallet!'),
                ],
              ),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFFD4AF37),
              content: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: Colors.black),
                  const SizedBox(width: 8),
                  Text(
                    'Bond ${result.displayName} is already in your wallet!',
                    style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          );
        }
      }
    }

    // Resume camera stream if needed
    if (mounted && _cameraController != null && _cameraController!.value.isInitialized) {
      _startImageStream();
    }
  }

  Future<void> _toggleTorch() async {
    if (_cameraController == null) return;
    try {
      _isTorchOn = !_isTorchOn;
      await _cameraController!.setFlashMode(
        _isTorchOn ? FlashMode.torch : FlashMode.off,
      );
      setState(() {});
    } catch (_) {}
  }

  Future<void> _switchCamera() async {
    if (_cameras == null || _cameras!.length < 2) return;
    _selectedCameraIndex = (_selectedCameraIndex + 1) % _cameras!.length;
    await _cameraController?.dispose();
    setState(() {
      _isCameraInitialized = false;
    });
    await _initializeCamera();
  }

  void _openManualEntry() {
    _showSinglePreviewModal(serial: '', series: null);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // 1. Camera Viewfinder or Placeholder / Error
          if (_isCameraInitialized && _cameraController != null)
            SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: _cameraController!.value.previewSize?.height ?? 1,
                  height: _cameraController!.value.previewSize?.width ?? 1,
                  child: CameraPreview(_cameraController!),
                ),
              ),
            )
          else
            _buildFallbackCameraView(),

          // 2. Guided Overlay with Golden Bounding Box
          _buildGuidedBoundingBoxOverlay(),

          // 3. Top Control Bar (Back, Flash, Switch, Single/Batch toggle)
          _buildTopBar(),

          // 4. Bottom Controls / Batch Tray
          if (_currentMode == ScanMode.batch)
            Align(
              alignment: Alignment.bottomCenter,
              child: BatchScannerTray(
                capturedBonds: _batchCapturedBonds,
                onRemoveBond: (index) {
                  setState(() {
                    final removed = _batchCapturedBonds.removeAt(index);
                    _batchCapturedSerials.remove(removed.serialNumber);
                  });
                },
                onSaveAll: () async {
                  if (_batchCapturedBonds.isEmpty) return;
                  final messenger = ScaffoldMessenger.of(context);
                  final navigator = Navigator.of(context);
                  final count = await widget.widgetWalletService.addBatch(_batchCapturedBonds);
                  if (mounted) {
                    navigator.pop();
                    messenger.showSnackBar(
                      SnackBar(
                        backgroundColor: const Color(0xFF006A4E),
                        content: Text('🎉 Successfully added $count bonds to your wallet!'),
                      ),
                    );
                  }
                },
              ),
            )
          else
            _buildSingleModeBottomBar(),

          // 5. Analyzing Spinner Overlay
          if (_isAnalyzingImage)
            Container(
              color: Colors.black.withOpacity(0.75),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFD4AF37)),
                      strokeWidth: 3,
                    ),
                    SizedBox(height: 20),
                    Text(
                      'Analyzing Prize Bond Serial...\nChecking Winning Draws',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFallbackCameraView() {
    return Container(
      color: const Color(0xFF0B192C),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.document_scanner, size: 72, color: Color(0xFFD4AF37)),
              const SizedBox(height: 16),
              Text(
                _cameraErrorMessage ?? 'Initializing Camera...',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 16),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF006A4E),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                ),
                onPressed: _pickImageFromGallery,
                icon: const Icon(Icons.photo_library),
                label: const Text('Upload Prize Bond Image'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGuidedBoundingBoxOverlay() {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Bangladesh ৳100 Prize Bond banknote has ~1.75:1 aspect ratio
        final boxWidth = constraints.maxWidth * 0.90;
        final boxHeight = boxWidth / 1.75;
        final topOffset = (constraints.maxHeight - boxHeight) * 0.32;
        final isDetected = _lastDetectedSerial != null;

        return Stack(
          children: [
            // Darkened scrim around target area
            ColorFiltered(
              colorFilter: ColorFilter.mode(
                Colors.black.withOpacity(0.55),
                BlendMode.srcOut,
              ),
              child: Stack(
                children: [
                  Container(
                    decoration: const BoxDecoration(
                      color: Colors.transparent,
                    ),
                    child: Container(color: Colors.black),
                  ),
                  Positioned(
                    top: topOffset,
                    left: (constraints.maxWidth - boxWidth) / 2,
                    width: boxWidth,
                    height: boxHeight,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Document Scan Info Header Badge (in-camera document scanner info)
            Positioned(
              top: topOffset - 40,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.85),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDetected ? const Color(0xFF00FF66) : const Color(0xFFD4AF37),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: (isDetected ? const Color(0xFF00FF66) : const Color(0xFFD4AF37))
                            .withOpacity(0.3),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isDetected ? Icons.verified : Icons.document_scanner,
                        size: 15,
                        color: isDetected ? const Color(0xFF00FF66) : const Color(0xFFFFF176),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _locale.isBangla
                            ? 'ডকুমেন্ট স্ক্যানার: ১০০ টাকা প্রাইজ বন্ড'
                            : 'Document Scanner: ৳100 Prize Bond',
                        style: TextStyle(
                          color: isDetected ? const Color(0xFF00FF66) : Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Golden / Green Bounding Box Frame
            Positioned(
              top: topOffset,
              left: (constraints.maxWidth - boxWidth) / 2,
              width: boxWidth,
              height: boxHeight,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDetected ? const Color(0xFF00FF66) : const Color(0xFFD4AF37),
                    width: 2.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (isDetected ? const Color(0xFF00FF66) : const Color(0xFFD4AF37)).withOpacity(0.3),
                      blurRadius: 12,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    _buildCornerAccent(top: 0, left: 0, isGreen: isDetected),
                    _buildCornerAccent(top: 0, right: 0, isGreen: isDetected),
                    _buildCornerAccent(bottom: 0, left: 0, isGreen: isDetected),
                    _buildCornerAccent(bottom: 0, right: 0, isGreen: isDetected),
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isDetected ? Icons.check_circle_outline : Icons.document_scanner,
                              color: isDetected
                                  ? const Color(0xFF00FF66)
                                  : const Color(0xFFD4AF37).withOpacity(0.85),
                              size: 32,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              isDetected
                                  ? (_locale.isBangla
                                      ? 'বন্ড শনাক্ত হয়েছে: ${DigitNormalizer.toBengaliDigits(_lastDetectedSerial!)}'
                                      : 'Bond Detected: $_lastDetectedSerial')
                                  : (_locale.isBangla
                                      ? 'সম্পূর্ণ প্রাইজ বন্ডটি ফ্রেমের ভেতর রাখুন\n(ডকুমেন্ট ও নম্বর স্বয়ংক্রিয়ভাবে ক্রপ হবে)'
                                      : 'Align Full Prize Bond Document\n(Auto-detects document & serial)'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: isDetected
                                    ? const Color(0xFF00FF66)
                                    : Colors.white.withOpacity(0.9),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                shadows: const [
                                  Shadow(blurRadius: 4, color: Colors.black),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Instructional banner (cleanly positioned below header badge, no overlap)
            Positioned(
              top: topOffset + boxHeight + 14,
              left: 24,
              right: 24,
              child: Text(
                _locale.isBangla
                    ? 'বন্ড বাঁকা বা দূরে থাকলে নিচের "ডকুমেন্ট স্ক্যান" বাটন চাপুন—অটো সোজা ও ক্রপ হবে!'
                    : 'For tilted bonds or auto background removal, tap Doc Scan below.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.88),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  shadows: const [Shadow(blurRadius: 6, color: Colors.black)],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCornerAccent({
    double? top,
    double? bottom,
    double? left,
    double? right,
    bool isGreen = false,
  }) {
    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      child: Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: isGreen ? const Color(0xFF00FF66) : const Color(0xFFD4AF37),
          borderRadius: BorderRadius.only(
            topLeft: top != null && left != null ? const Radius.circular(14) : Radius.zero,
            topRight: top != null && right != null ? const Radius.circular(14) : Radius.zero,
            bottomLeft: bottom != null && left != null ? const Radius.circular(14) : Radius.zero,
            bottomRight: bottom != null && right != null ? const Radius.circular(14) : Radius.zero,
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white, size: 28),
              onPressed: () => Navigator.pop(context),
            ),
            const Spacer(),
            // Single / Batch Mode Selector
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white24),
              ),
              child: Row(
                children: [
                  _modeButton(title: _locale.isBangla ? 'একক' : 'Single', mode: ScanMode.single),
                  _modeButton(title: _locale.isBangla ? 'একাধিক' : 'Batch', mode: ScanMode.batch),
                ],
              ),
            ),
            const Spacer(),
            const LanguageToggleButton(),
            IconButton(
              icon: Icon(
                _isTorchOn ? Icons.flash_on : Icons.flash_off,
                color: _isTorchOn ? const Color(0xFFD4AF37) : Colors.white,
              ),
              onPressed: _toggleTorch,
            ),
            IconButton(
              icon: const Icon(Icons.flip_camera_ios, color: Colors.white),
              onPressed: _switchCamera,
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeButton({required String title, required ScanMode mode}) {
    final isSelected = _currentMode == mode;
    return GestureDetector(
      onTap: () {
        setState(() {
          _currentMode = mode;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF006A4E) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          title,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.white70,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _buildSingleModeBottomBar() {
    return Positioned(
      bottom: 22,
      left: 14,
      right: 14,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: _theme.surfaceColor.withOpacity(0.94),
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: _theme.borderColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.55),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            // 1. Gallery Upload
            _bottomActionIcon(
              icon: Icons.photo_library_rounded,
              label: _locale.isBangla ? 'গ্যালারি' : 'Gallery',
              onTap: _pickImageFromGallery,
            ),

            // 2. Smart Document Scanner (Auto-crop + Perspective Straighten)
            GestureDetector(
              onTap: _scanWithDocumentScanner,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: _theme.accentColor,
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [
                    BoxShadow(
                      color: _theme.accentColor.withOpacity(0.40),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.document_scanner_rounded, color: _theme.accentOnColor, size: 22),
                    const SizedBox(width: 7),
                    Text(
                      _locale.isBangla ? 'ডক স্ক্যান' : 'Doc Scan',
                      style: TextStyle(
                        color: _theme.accentOnColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 3. Quick Shutter
            _bottomActionIcon(
              icon: Icons.camera_alt_rounded,
              label: _locale.isBangla ? 'ক্যাপচার' : 'Snap',
              onTap: _captureAndScanPhoto,
            ),

            // 4. Manual Entry
            _bottomActionIcon(
              icon: Icons.keyboard_rounded,
              label: _locale.isBangla ? 'লিখুন' : 'Type',
              onTap: _openManualEntry,
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomActionIcon({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 24),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
