import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// Holds metadata about the latest public GitHub Release.
class AppUpdateInfo {
  final bool hasUpdate;
  final String currentVersion;
  final String latestVersion;
  final String downloadUrl;
  final String releasePageUrl;
  final String releaseNotes;
  final int? fileSizeBytes;

  const AppUpdateInfo({
    required this.hasUpdate,
    required this.currentVersion,
    required this.latestVersion,
    required this.downloadUrl,
    required this.releasePageUrl,
    required this.releaseNotes,
    this.fileSizeBytes,
  });

  String? get formattedFileSize {
    if (fileSizeBytes == null || fileSizeBytes! <= 0) return null;
    final mb = fileSizeBytes! / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }
}

/// Zero-rate-limit GitHub Releases updater + privacy-safe anonymous install ping.
class UpdateService {
  static const String currentVersion = '1.1.0';
  static const String githubRepo = 'Tasnimul-Shakil/PrizeBondChecker';
  static const String appNamespace = 'tasnimul-prizebondchecker';
  static const String _prefsKeyStatsPinged = 'statsPingedV1';

  static const String latestReleaseWebUrl =
      'https://github.com/$githubRepo/releases/latest';
  static const String directApkUrl =
      'https://github.com/$githubRepo/releases/latest/download/PrizeBondScanner-Mobile.apk';
  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/$githubRepo/releases/latest';
  static const String abacusHitUrl =
      'https://abacus.jasoncameron.dev/hit/$appNamespace/mobile_installs';

  /// Compares two semantic version strings (e.g. "1.2.0" vs "1.1.0").
  static bool isNewerVersion(String remote, String local) {
    List<int> parseParts(String v) {
      final clean = v
          .trim()
          .replaceFirst(RegExp(r'^[vV]'), '')
          .split('+')
          .first
          .split('-')
          .first;
      return clean.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    }

    final r = parseParts(remote);
    final l = parseParts(local);
    final maxLen = r.length > l.length ? r.length : l.length;

    for (int i = 0; i < maxLen; i++) {
      final rv = i < r.length ? r[i] : 0;
      final lv = i < l.length ? l[i] : 0;
      if (rv > lv) return true;
      if (rv < lv) return false;
    }
    return false;
  }

  /// Sends a single silent anonymous install ping on first launch only.
  /// Contains zero personal data — only increments an integer counter.
  static Future<void> pingAnonymousInstallOnce() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_prefsKeyStatsPinged) == true) return;

      final response = await http
          .get(Uri.parse(abacusHitUrl))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        await prefs.setBool(_prefsKeyStatsPinged, true);
      }
    } catch (_) {
      // Silently ignore offline/network errors; retry on next launch.
    }
  }

  /// Zero-rate-limit update check:
  /// 1. Primary: HEAD request (followRedirects=false) to `/releases/latest`
  ///    and parse `Location` header for `/releases/tag/(vX.Y.Z)`.
  /// 2. Optional enrichment: fetch GitHub API solely for release notes & file size.
  static Future<AppUpdateInfo?> checkForUpdate() async {
    final client = http.Client();
    try {
      final headRequest = http.Request('HEAD', Uri.parse(latestReleaseWebUrl))
        ..followRedirects = false
        ..headers['User-Agent'] = 'PrizeBondScanner/$currentVersion';

      final streamed = await client.send(headRequest).timeout(const Duration(seconds: 10));
      final location = streamed.headers['location'] ?? '';

      final tagMatch = RegExp(r'/releases/tag/(v?[\w\.\-]+)').firstMatch(location);
      if (tagMatch == null) {
        return null;
      }

      final tagName = tagMatch.group(1) ?? '';
      final cleanLatest = tagName.replaceFirst(RegExp(r'^[vV]'), '');
      final hasUpdate = isNewerVersion(cleanLatest, currentVersion);

      String downloadUrl = directApkUrl;
      String releasePageUrl = 'https://github.com/$githubRepo/releases/tag/$tagName';
      String releaseNotes = '';
      int? fileSizeBytes;

      // Optional enrichment from api.github.com (silently ignore failures/rate limits)
      try {
        final apiResponse = await client
            .get(
              Uri.parse(latestReleaseApiUrl),
              headers: const {
                'Accept': 'application/vnd.github+json',
                'User-Agent': 'PrizeBondScanner/$currentVersion',
              },
            )
            .timeout(const Duration(seconds: 6));

        if (apiResponse.statusCode == 200) {
          final Map<String, dynamic> data =
              jsonDecode(utf8.decode(apiResponse.bodyBytes));
          releaseNotes = (data['body'] as String?)?.trim() ?? '';
          releasePageUrl = (data['html_url'] as String?) ?? releasePageUrl;

          final assets = data['assets'] as List<dynamic>? ?? [];
          for (final asset in assets) {
            if (asset is Map<String, dynamic>) {
              final name = (asset['name'] as String?)?.toLowerCase() ?? '';
              final url = asset['browser_download_url'] as String?;
              final size = asset['size'] as int?;
              if (url != null &&
                  (name == 'prizebondscanner-mobile.apk' || name == 'app-release.apk')) {
                downloadUrl = url;
                fileSizeBytes = size;
                break;
              }
              if (url != null && name.endsWith('.apk') && downloadUrl == directApkUrl) {
                downloadUrl = url;
                fileSizeBytes = size;
              }
            }
          }
        }
      } catch (_) {
        // Optional enrichment failed — HEAD check still succeeded.
      }

      return AppUpdateInfo(
        hasUpdate: hasUpdate,
        currentVersion: currentVersion,
        latestVersion: cleanLatest,
        downloadUrl: downloadUrl,
        releasePageUrl: releasePageUrl,
        releaseNotes: releaseNotes,
        fileSizeBytes: fileSizeBytes,
      );
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  /// Opens an external HTTPS URL in the user's system browser.
  static Future<bool> openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// Shows a clean in-app update dialog that opens the direct APK download in the browser.
  static Future<void> showUpdateDialog(
    BuildContext context,
    AppUpdateInfo info, {
    required bool isBangla,
  }) async {
    final sizeText = info.formattedFileSize;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141822),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF006A4E).withOpacity(0.35),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.system_update, color: Color(0xFF00FF66), size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                isBangla ? 'নতুন আপডেট পাওয়া গেছে!' : 'New Update Available!',
                style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF0F1014),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white12),
              ),
              child: Text(
                isBangla
                    ? 'বর্তমান: v${info.currentVersion}  →  নতুন: v${info.latestVersion}${sizeText != null ? " ($sizeText)" : ""}'
                    : 'Current: v${info.currentVersion}  →  Latest: v${info.latestVersion}${sizeText != null ? " ($sizeText)" : ""}',
                style: const TextStyle(
                  color: Color(0xFFEA883E),
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (info.releaseNotes.isNotEmpty) ...[
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: SingleChildScrollView(
                  child: Text(
                    info.releaseNotes,
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.45),
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              isBangla ? 'পরে' : 'Later',
              style: const TextStyle(color: Colors.white60),
            ),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF006A4E),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            icon: const Icon(Icons.download_rounded, size: 18),
            label: Text(isBangla ? 'APK ডাউনলোড করুন' : 'Download APK'),
            onPressed: () {
              Navigator.pop(ctx);
              openUrl(info.downloadUrl);
            },
          ),
        ],
      ),
    );
  }
}
