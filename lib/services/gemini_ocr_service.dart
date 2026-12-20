import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/digit_normalizer.dart';
import 'locale_service.dart';
import 'theme_service.dart';
import 'update_service.dart';

/// Result returned by Gemini Vision OCR for a Bangladesh ৳100 Prize Bond image.
class GeminiBondScanResult {
  final String serial;
  final String? series;

  const GeminiBondScanResult({
    required this.serial,
    this.series,
  });
}

/// Optional online AI OCR service using Google Gemini Vision (free tier supported).
///
/// Specifically tuned for Bangladesh Bank's vintage letterpress/engraved Bengali
/// numeral font where `৯` (9) and `১` (1) look very similar to generic Devanagari OCR.
///
/// Privacy & Security:
/// - No API key is ever hardcoded in source code or committed to GitHub.
/// - Users store their own free key locally in `SharedPreferences`.
/// - When no key is configured or offline, the scanner silently falls back to on-device ML Kit.
class GeminiOcrService extends ChangeNotifier {
  static final GeminiOcrService _instance = GeminiOcrService._internal();
  factory GeminiOcrService() => _instance;
  GeminiOcrService._internal();

  static const String _prefsKeyApiKey = 'gemini_api_key_v1';
  static const String _prefsKeyEnabled = 'gemini_vision_enabled_v1';
  static const String _modelEndpoint =
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent';
  static const String apiKeyHelpUrl = 'https://aistudio.google.com/apikey';

  String _apiKey = '';
  bool _isEnabled = true;

  String get apiKey => _apiKey;
  bool get isEnabled => _isEnabled;
  bool get isReady => _isEnabled && _apiKey.trim().isNotEmpty;

  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _apiKey = prefs.getString(_prefsKeyApiKey) ?? '';
      _isEnabled = prefs.getBool(_prefsKeyEnabled) ?? true;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> saveSettings({required String apiKey, required bool enabled}) async {
    _apiKey = apiKey.trim();
    _isEnabled = enabled;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKeyApiKey, _apiKey);
      await prefs.setBool(_prefsKeyEnabled, _isEnabled);
    } catch (_) {}
  }

  Future<void> clearApiKey() async {
    _apiKey = '';
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKeyApiKey);
    } catch (_) {}
  }

  /// Sends the bond image to Gemini Vision and extracts the exact 7-digit serial number.
  /// Returns `null` if disabled, no key is set, offline, or parsing fails.
  Future<GeminiBondScanResult?> extractBondFromFile(String imagePath) async {
    if (!isReady) return null;

    try {
      final file = File(imagePath);
      if (!await file.exists()) return null;

      final bytes = await file.readAsBytes();
      final base64Image = base64Encode(bytes);

      const prompt = '''
You are an expert OCR reader for Bangladesh 100 Taka Prize Bonds (বাংলাদেশ ১০০ টাকার প্রাইজ বন্ড).

Read the EXACT 7-digit serial number printed on the bond (it appears twice: top-left below "একশত টাকা" and bottom-right).

CRITICAL FONT RULE for vintage Bangladesh Bank engraved Bengali numerals:
- Bengali ৯ (9) has an OPEN top curve / small gap on the upper side before curving down into a hook/tail — DO NOT confuse it with ১ (1)!
- Bengali ১ (1) has a more closed small oval/loop attached cleanly to the stroke.
- Compare suspicious digits carefully with the "১০০" printed in the top-left corner ornament.
- Look at BOTH occurrences (top-left and bottom-right) and cross-verify every single digit!
- Output the 7-digit serial in standard ASCII English digits (0-9).

Respond ONLY with valid JSON (no markdown fences, no extra explanation):
{"serial":"0123456","series":"খ ঠ"}
If no 7-digit prize bond serial is clearly visible, respond with:
{"serial":"","series":""}
''';

      final uri = Uri.parse('$_modelEndpoint?key=$_apiKey');
      final response = await http
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': prompt},
                    {
                      'inline_data': {
                        'mime_type': 'image/jpeg',
                        'data': base64Image,
                      },
                    },
                  ],
                },
              ],
              'generationConfig': {
                'temperature': 0.0,
                'maxOutputTokens': 80,
              },
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        return null;
      }

      final Map<String, dynamic> payload = jsonDecode(utf8.decode(response.bodyBytes));
      final candidates = payload['candidates'] as List<dynamic>?;
      if (candidates == null || candidates.isEmpty) return null;

      final content = candidates.first['content'] as Map<String, dynamic>?;
      final parts = content?['parts'] as List<dynamic>?;
      if (parts == null || parts.isEmpty) return null;

      final rawText = (parts.first['text'] as String?)?.trim() ?? '';
      if (rawText.isEmpty) return null;

      // Strip accidental markdown code fences if present
      final cleanText = rawText
          .replaceAll(RegExp(r'```json\s*', caseSensitive: false), '')
          .replaceAll('```', '')
          .trim();

      String? serial;
      String? series;
      try {
        final Map<String, dynamic> parsed = jsonDecode(cleanText);
        serial = DigitNormalizer.normalizeSerial(parsed['serial']?.toString() ?? '');
        final rawSeries = parsed['series']?.toString().trim();
        if (rawSeries != null && rawSeries.isNotEmpty) {
          series = rawSeries;
        }
      } catch (_) {
        // Fallback regex if Gemini returned plain text
        final scanned = DigitNormalizer.extractPrimaryBond(cleanText);
        if (scanned.isValid) {
          serial = scanned.serial;
          series = scanned.series;
        }
      }

      if (serial != null && serial.length == 7) {
        return GeminiBondScanResult(serial: serial, series: series);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Displays a clean bilingual dialog allowing the user to configure their free Gemini API key.
  static Future<void> showSettingsDialog(BuildContext context) async {
    final service = GeminiOcrService();
    final locale = LocaleService();
    final theme = ThemeService();
    final isBn = locale.isBangla;

    final keyController = TextEditingController(text: service.apiKey);
    bool enabled = service.isEnabled;
    bool obscure = true;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          return AlertDialog(
            backgroundColor: theme.surfaceColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: theme.borderColor),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: theme.accentSoftColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.auto_awesome_rounded, color: theme.accentColor, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isBn ? 'AI ভিশন স্ক্যান (Gemini)' : 'AI Vision Scan (Gemini)',
                    style: TextStyle(
                      color: theme.textPrimary,
                      fontSize: 16.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isBn
                        ? 'বাংলাদেশ ব্যাংকের পুরোনো ফন্টে ৯ ও ১ আলাদা করতে ফ্রি Gemini API Key দিন। অফলাইনে বা কী না থাকলে সাধারণ ML Kit স্বয়ংক্রিয়ভাবে চলবে।'
                        : 'Add your free Gemini API key for maximum accuracy on vintage Bengali 9 vs 1 digits. Automatically falls back to offline ML Kit if unset or offline.',
                    style: TextStyle(color: theme.textSecondary, fontSize: 12.5, height: 1.45),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: theme.accentColor,
                    title: Text(
                      isBn ? 'AI ভিশন চালু রাখুন' : 'Enable AI Vision OCR',
                      style: TextStyle(color: theme.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                    value: enabled,
                    onChanged: (v) => setDialogState(() => enabled = v),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: keyController,
                    obscureText: obscure,
                    style: TextStyle(color: theme.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      labelText: 'Gemini API Key',
                      hintText: 'AIza...',
                      labelStyle: TextStyle(color: theme.accentColor, fontSize: 12),
                      hintStyle: TextStyle(color: theme.textMuted),
                      filled: true,
                      fillColor: theme.surfaceElevated,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                          color: theme.textMuted,
                          size: 20,
                        ),
                        onPressed: () => setDialogState(() => obscure = !obscure),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: () => UpdateService.openUrl(apiKeyHelpUrl),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        isBn
                            ? '🔑 ফ্রি API Key নিতে ক্লিক করুন (aistudio.google.com)'
                            : '🔑 Get a free API key (aistudio.google.com)',
                        style: TextStyle(
                          color: theme.accentColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              if (service.apiKey.isNotEmpty)
                TextButton(
                  onPressed: () async {
                    await service.clearApiKey();
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: Text(
                    isBn ? 'মুছুন' : 'Clear',
                    style: TextStyle(color: theme.dangerColor),
                  ),
                ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(
                  isBn ? 'বাতিল' : 'Cancel',
                  style: TextStyle(color: theme.textSecondary),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.accentColor,
                  foregroundColor: theme.accentOnColor,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () async {
                  await service.saveSettings(
                    apiKey: keyController.text,
                    enabled: enabled,
                  );
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        backgroundColor: theme.successColor,
                        content: Text(
                          service.isReady
                              ? (isBn
                                  ? 'AI ভিশন OCR চালু হয়েছে!'
                                  : 'Gemini AI Vision OCR is now active!')
                              : (isBn
                                  ? 'সেটিংস সেভ হয়েছে (অফলাইন ML Kit চালু)।'
                                  : 'Settings saved (using offline ML Kit).'),
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    );
                  }
                },
                child: Text(
                  isBn ? 'সংরক্ষণ করুন' : 'Save',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
