import 'dart:io';
import 'package:flutter/material.dart';
import '../../core/digit_normalizer.dart';
import '../../core/matching_engine.dart';
import '../../models/bond.dart';
import '../../models/draw.dart';
import '../../services/document_cropper_service.dart';
import '../../services/locale_service.dart';
import '../../services/theme_service.dart';
import '../../services/wallet_service.dart';

/// Bottom modal sheet shown after a single bond is scanned to allow manual verification,
/// instant prize match checking, photo preview, and duplicate-safe saving.
class PreviewEditModal extends StatefulWidget {
  final String initialSerial;
  final String? imagePath;
  final MatchingEngine matchingEngine;
  final WalletService walletService;
  final bool usedAi;

  const PreviewEditModal({
    super.key,
    required this.initialSerial,
    this.imagePath,
    required this.matchingEngine,
    required this.walletService,
    this.usedAi = false,
  });

  @override
  State<PreviewEditModal> createState() => _PreviewEditModalState();
}

class _PreviewEditModalState extends State<PreviewEditModal> {
  late final TextEditingController _serialController;
  late final TextEditingController _tagController;
  final LocaleService _locale = LocaleService();
  final ThemeService _theme = ThemeService();
  String? _currentImagePath;
  int _imageKeyIndex = 0;

  List<PrizeMatchResult> _instantMatches = [];

  @override
  void initState() {
    super.initState();
    _currentImagePath = widget.imagePath;
    _serialController = TextEditingController(text: widget.initialSerial);
    _tagController = TextEditingController();

    _runInstantCheck();
    _serialController.addListener(_runInstantCheck);
  }

  Future<void> _rotateImage() async {
    if (_currentImagePath == null) return;
    final rotated = await DocumentCropperService().rotateImageFile(_currentImagePath!, 90);
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    setState(() {
      _currentImagePath = rotated;
      _imageKeyIndex++;
    });
  }

  @override
  void dispose() {
    _serialController.dispose();
    _tagController.dispose();
    super.dispose();
  }

  void _runInstantCheck() {
    final serial = DigitNormalizer.normalizeSerial(_serialController.text);
    if (serial != null && serial.length == 7) {
      final matches = widget.matchingEngine.checkSerialString(serial);
      setState(() {
        _instantMatches = matches;
      });
    } else {
      setState(() {
        _instantMatches = [];
      });
    }
  }

  bool get _isAlreadyInWallet {
    final serial = DigitNormalizer.normalizeSerial(_serialController.text);
    if (serial == null) return false;
    return widget.walletService.containsSerial(serial);
  }

  /// Flips an ambiguous digit (1 ↔ 9) with a single tap without opening the keyboard.
  void _toggleOneNineAt(int index) {
    final current = DigitNormalizer.toEnglishDigits(_serialController.text).padRight(7, '0');
    if (index < 0 || index >= current.length) return;
    final ch = current[index];
    final replacement = ch == '1' ? '9' : (ch == '9' ? '1' : null);
    if (replacement == null) {
      _showQuickDigitPicker(index, ch);
      return;
    }
    final updated = current.substring(0, index) + replacement + current.substring(index + 1);
    _serialController.text = updated;
    _serialController.selection = TextSelection.collapsed(offset: updated.length);
  }

  /// Compact 0-9 quick picker when tapping any non-1/9 digit chip.
  void _showQuickDigitPicker(int index, String currentDigit) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _theme.surfaceColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _locale.isBangla
                  ? '${DigitNormalizer.toBengaliDigits((index + 1).toString())} নম্বর সংখ্যাটি নির্বাচন করুন'
                  : 'Pick digit #${index + 1}',
              style: TextStyle(
                color: _theme.textPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: List.generate(10, (d) {
                final digitStr = d.toString();
                final isSelected = digitStr == currentDigit;
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    final current =
                        DigitNormalizer.toEnglishDigits(_serialController.text).padRight(7, '0');
                    final updated =
                        current.substring(0, index) + digitStr + current.substring(index + 1);
                    _serialController.text = updated;
                    _serialController.selection = TextSelection.collapsed(offset: updated.length);
                    Navigator.pop(ctx);
                  },
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: isSelected ? _theme.accentColor : _theme.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected ? _theme.accentColor : _theme.borderColor,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          DigitNormalizer.toBengaliDigits(digitStr),
                          style: TextStyle(
                            color: isSelected ? _theme.accentOnColor : _theme.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          digitStr,
                          style: TextStyle(
                            color: isSelected
                                ? _theme.accentOnColor.withOpacity(0.8)
                                : _theme.textMuted,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInteractiveDigitStrip(String currentSerial) {
    final normalized = DigitNormalizer.toEnglishDigits(currentSerial).replaceAll(RegExp(r'\D'), '');
    if (normalized.length != 7) return const SizedBox.shrink();

    final hasAmbiguous = normalized.contains('1') || normalized.contains('9');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        if (hasAmbiguous) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: _theme.accentSoftColor,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _theme.accentColor.withOpacity(0.4)),
            ),
            child: Row(
              children: [
                Icon(Icons.touch_app_rounded, color: _theme.accentColor, size: 16),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    _locale.isBangla
                        ? 'যেকোনো সংখ্যায় ট্যাপ করে বদলান (১↔৯ সরাসরি বদলে যাবে)।'
                        : 'Tap any digit below to change it (highlighted 1↔9 flips in 1 tap).',
                    style: TextStyle(
                      color: _theme.textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(7, (i) {
            final d = normalized[i];
            final bn = DigitNormalizer.toBengaliDigits(d);
            final isOneOrNine = d == '1' || d == '9';

            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: i < 6 ? 5 : 0),
                child: InkWell(
                  borderRadius: BorderRadius.circular(11),
                  onTap: () => _toggleOneNineAt(i),
                  onLongPress: () => _showQuickDigitPicker(i, d),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: isOneOrNine ? _theme.accentSoftColor : _theme.surfaceElevated,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: isOneOrNine ? _theme.accentColor : _theme.borderColor,
                        width: isOneOrNine ? 1.5 : 1.0,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          bn,
                          style: TextStyle(
                            color: isOneOrNine ? _theme.accentColor : _theme.textPrimary,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          isOneOrNine ? '$d ↕' : d,
                          style: TextStyle(
                            color: isOneOrNine ? _theme.accentColor : _theme.textMuted,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWinner = _instantMatches.isNotEmpty;
    final currentSerial = _serialController.text.trim();
    final bengaliPreview = DigitNormalizer.toBengaliDigits(currentSerial);
    final isAlreadySaved = _isAlreadyInWallet;

    return Container(
      decoration: BoxDecoration(
        color: _theme.surfaceColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header
            Row(
              children: [
                Icon(Icons.verified_rounded, color: _theme.accentColor, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _locale.isBangla ? 'বন্ড নম্বর যাচাই করুন' : 'Verify Bond Number',
                    style: TextStyle(
                      color: _theme.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: widget.usedAi
                        ? _theme.successColor.withOpacity(0.18)
                        : _theme.surfaceElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: widget.usedAi ? _theme.successColor : _theme.borderColor,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        widget.usedAi ? Icons.auto_awesome_rounded : Icons.offline_bolt_rounded,
                        size: 13,
                        color: widget.usedAi ? _theme.successColor : _theme.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        widget.usedAi ? 'AI' : 'ML Kit',
                        style: TextStyle(
                          color: widget.usedAi ? _theme.successColor : _theme.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close, color: _theme.textSecondary),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Instant Winner Alert Banner
            if (isWinner) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF006A4E), Color(0xFF0F9D58)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0F9D58).withOpacity(0.4),
                      blurRadius: 10,
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const Text('🎉', style: TextStyle(fontSize: 28)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _locale.isBangla ? 'বিজয়ী বন্ড পাওয়া গেছে!' : 'WINNING BOND DETECTED!',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_locale.isBangla ? _instantMatches.first.tierNameBn : _instantMatches.first.tierName} - ${_locale.formatCurrency(_instantMatches.first.prizeAmount)}',
                            style: const TextStyle(
                              color: Color(0xFFFFF176),
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            '${_locale.t('draw_no')}${_locale.formatNumber(_instantMatches.first.drawNumber)}',
                            style: const TextStyle(color: Colors.white70, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Duplicate Warning Banner
            if (isAlreadySaved) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFD4AF37).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFD4AF37).withOpacity(0.4)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, color: Color(0xFFD4AF37), size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _locale.t('duplicate_bond_msg'),
                        style: const TextStyle(
                          color: Color(0xFFFFF176),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Full Prize Bond Document Preview with Rotate & Zoom
            if (_currentImagePath != null && File(_currentImagePath!).existsSync()) ...[
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 220),
                decoration: BoxDecoration(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFD4AF37).withOpacity(0.5), width: 1.5),
                ),
                padding: const EdgeInsets.all(6),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    InteractiveViewer(
                      minScale: 0.8,
                      maxScale: 3.5,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                        child: Image.file(
                          File(_currentImagePath!),
                          key: ValueKey('preview_img_$_imageKeyIndex'),
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Material(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: _rotateImage,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.rotate_right, size: 14, color: Color(0xFFFFF176)),
                                SizedBox(width: 4),
                                Text(
                                  'Rotate',
                                  style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 4,
                      left: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.document_scanner, size: 12, color: Color(0xFFFFF176)),
                            SizedBox(width: 4),
                            Text(
                              'Full Document',
                              style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Verify digits reminder banner (prevents saving misread OCR numbers)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: _theme.accentSoftColor,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: _theme.accentColor.withOpacity(0.35)),
              ),
              child: Row(
                children: [
                  Icon(Icons.visibility_rounded, color: _theme.accentColor, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _locale.isBangla
                          ? 'সংরক্ষণের আগে ছবির সাথে ৭টি সংখ্যা মিলিয়ে নিন (প্রয়োজনে জুম বা এডিট করুন)।'
                          : 'Double-check all 7 digits against the photo before saving (pinch to zoom).',
                      style: TextStyle(
                        color: _theme.textPrimary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 7-Digit Serial Input (Full Width, Number-only, Large & Prominent)
            TextField(
              controller: _serialController,
              keyboardType: TextInputType.number,
              maxLength: 7,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
                letterSpacing: 4,
              ),
              decoration: InputDecoration(
                counterText: '',
                labelText: _locale.isBangla ? '৭-সংখ্যার বন্ড নম্বর' : '7-Digit Bond Number',
                hintText: '0786345',
                hintStyle: const TextStyle(color: Colors.white24, letterSpacing: 4),
                labelStyle: const TextStyle(color: Colors.white60),
                filled: true,
                fillColor: Colors.white.withOpacity(0.06),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFF00FF66), width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Bengali Numeral preview
            _buildInteractiveDigitStrip(currentSerial),
            const SizedBox(height: 10),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.04),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Text(
                    'বাংলা সংখ্যা: ',
                    style: TextStyle(color: Colors.white60, fontSize: 13),
                  ),
                  Text(
                    bengaliPreview.isNotEmpty ? bengaliPreview : '-------',
                    style: const TextStyle(
                      color: Color(0xFFD4AF37),
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                    ),
                  ),
                  const Spacer(),
                  const Text(
                    '৳১০০ প্রাইজবন্ড',
                    style: TextStyle(color: Colors.white38, fontSize: 11),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Optional Tag input
            TextField(
              controller: _tagController,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(
                labelText: _locale.isBangla
                    ? 'ট্যাগ / লেবেল (ঐচ্ছিক, যেমন: উপহার, ব্যক্তিগত)'
                    : 'Tag / Label (Optional, e.g. Gift, Personal)',
                labelStyle: const TextStyle(color: Colors.white60),
                filled: true,
                fillColor: Colors.white.withOpacity(0.06),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 22),

            // Confirm & Save Button
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isAlreadySaved ? Colors.white24 : const Color(0xFF006A4E),
                foregroundColor: isAlreadySaved ? Colors.white54 : Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: isAlreadySaved
                  ? null
                  : () {
                      final serial = DigitNormalizer.normalizeSerial(_serialController.text);
                      if (serial == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            backgroundColor: Colors.redAccent,
                            content: Text('Please enter a valid 7-digit bond serial number.'),
                          ),
                        );
                        return;
                      }

                      if (widget.walletService.containsSerial(serial)) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            backgroundColor: Color(0xFFD4AF37),
                            content: Text('This bond is already in your wallet!'),
                          ),
                        );
                        return;
                      }

                      final confirmedBond = Bond(
                        serialNumber: serial,
                        imagePath: _currentImagePath,
                        tags: _tagController.text.trim().isNotEmpty
                            ? [_tagController.text.trim()]
                            : [],
                      );

                      Navigator.pop(context, confirmedBond);
                    },
              child: Text(
                isAlreadySaved
                    ? (_locale.isBangla ? 'ইতিমধ্যে ওয়ালেটে আছে' : 'Already in Wallet')
                    : (_locale.isBangla ? 'নিশ্চিত ও ওয়ালেটে সংরক্ষণ' : 'Confirm & Save to Wallet'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
