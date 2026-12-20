import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/locale_service.dart';
import '../services/update_service.dart';

/// Developer profile & Buy Me a Coffee (bKash) modal dialog
/// matching the user's signature BanditXLive design.
class DeveloperAboutDialog extends StatelessWidget {
  const DeveloperAboutDialog({super.key});

  static const String developerName = 'M. Tasnimul Hoque';
  static const String brandName = 'BanditXLive';
  static const String bkashNumber = '01515608212';
  static const String facebookUrl = 'https://www.facebook.com/MTasnimulHoque/';
  static const String youtubeUrl = 'https://www.youtube.com/@BanditXLive';

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const DeveloperAboutDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = LocaleService();
    final isBn = locale.isBangla;

    return Dialog(
      backgroundColor: const Color(0xFF141822),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: Colors.white10),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: Logo + Name + Brand/Version
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    'assets/images/app_logo.png',
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: const Color(0xFF006A4E),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.stars, color: Color(0xFFD4AF37), size: 28),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        developerName,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        '$brandName • Prize Bond Scanner v${UpdateService.currentVersion}',
                        style: TextStyle(
                          color: Color(0xFFD4AF37),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Description Box
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.04),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white10),
              ),
              child: const Text(
                'Prize Bond Scanner is built for fast, modern, ad-free Bangladesh ৳100 prize bond scanning, offline wallet tracking, and automatic official draw result checking.\n\n'
                'Built With: Flutter + Google ML Kit OCR for Android & GitHub Actions auto-sync for official Bangladesh Bank draws.',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Buy Me a Coffee (bKash) Card
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFE2136E).withOpacity(0.10),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0xFFE2136E).withOpacity(0.45),
                ),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '☕ Buy Me a Coffee (bKash)',
                          style: TextStyle(
                            color: Color(0xFFFF6CA8),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          bkashNumber,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE2136E),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: Text(
                      isBn ? 'কপি' : 'Copy',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    onPressed: () {
                      Clipboard.setData(const ClipboardData(text: bkashNumber));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: const Color(0xFFE2136E),
                          duration: const Duration(seconds: 2),
                          content: Text(
                            isBn
                                ? 'bKash নম্বর কপি হয়েছে: $bkashNumber ☕'
                                : 'bKash number copied: $bkashNumber ☕',
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Facebook Button
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1877F2),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.facebook_rounded, size: 22),
              label: const Text(
                'Facebook — $developerName',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              onPressed: () => UpdateService.openUrl(facebookUrl),
            ),
            const SizedBox(height: 10),

            // YouTube Button
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF0000),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.play_circle_fill_rounded, size: 22),
              label: const Text(
                'YouTube — @$brandName',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              onPressed: () => UpdateService.openUrl(youtubeUrl),
            ),
            const SizedBox(height: 14),

            // Close Button
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  isBn ? 'বন্ধ করুন' : 'Close',
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
