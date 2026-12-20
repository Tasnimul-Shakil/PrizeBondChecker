import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/digit_normalizer.dart';
import '../core/matching_engine.dart';
import '../models/draw.dart';

/// Service responsible for managing draw history data, bundled offline assets,
/// remote sync from official/hosted endpoints, and coordinating with [MatchingEngine].
class DrawService extends ChangeNotifier {
  static const String _prefsKeyCachedDraws = 'cached_draws_json';
  static const String _prefsKeyLastSyncTime = 'last_sync_timestamp';
  static const String _prefsKeyLatestDrawNo = 'latest_draw_no';
  static const String _prefsKeyLastUpdated = 'last_updated_date';
  static const String _prefsKeySyncUrl = 'remote_draws_sync_url';

  /// Default remote hosted endpoint URL.
  /// Automatically updated by `.github/workflows/sync_draws.yml`.
  static const String defaultRemoteUrl =
      'https://raw.githubusercontent.com/Tasnimul-Shakil/PrizeBondChecker/main/data/draws_endpoint.json';

  final MatchingEngine matchingEngine;
  List<Draw> _draws = [];
  DateTime? _lastSyncTime;
  String? _lastUpdatedDate;
  int? _latestDrawNo;
  bool _isLoading = false;
  bool _isOfflineFallback = false;
  String _syncUrl = defaultRemoteUrl;

  DrawService({MatchingEngine? engine})
      : matchingEngine = engine ?? MatchingEngine();

  List<Draw> get draws => List.unmodifiable(_draws);
  DateTime? get lastSyncTime => _lastSyncTime;
  String? get lastUpdatedDate => _lastUpdatedDate;
  int? get latestDrawNo => _latestDrawNo ?? latestDraw?.drawNumber;
  bool get isLoading => _isLoading;
  bool get isOfflineFallback => _isOfflineFallback;
  String get currentSyncUrl => _syncUrl;
  int get totalWinningNumbers => matchingEngine.winningNumbersSet.length;

  /// Initializes the service:
  /// 1. Loads both cached SharedPreferences and bundled asset `assets/data/draws_history.json`.
  /// 2. Always selects whichever payload has the higher `latest_draw_no` (so app updates
  ///    with newer bundled draws supersede older cached draws).
  /// 3. Builds the O(1) inverted index in [matchingEngine].
  /// 4. Schedules a non-blocking background sync check.
  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      _syncUrl = prefs.getString(_prefsKeySyncUrl) ?? defaultRemoteUrl;
      final cachedJson = prefs.getString(_prefsKeyCachedDraws);
      final lastSyncIso = prefs.getString(_prefsKeyLastSyncTime);
      _lastUpdatedDate = prefs.getString(_prefsKeyLastUpdated);

      if (lastSyncIso != null) {
        _lastSyncTime = DateTime.tryParse(lastSyncIso);
      }

      String? assetJson;
      int assetLatestNo = 0;
      try {
        assetJson = await rootBundle.loadString('assets/data/draws_history.json');
        final assetPayload = DrawsPayload.fromJson(jsonDecode(assetJson));
        assetLatestNo = assetPayload.latestDrawNo;
      } catch (_) {
        assetJson = null;
      }

      int cacheLatestNo = 0;
      bool validCache = false;
      if (cachedJson != null && cachedJson.isNotEmpty) {
        try {
          final cachePayload = DrawsPayload.fromJson(jsonDecode(cachedJson));
          cacheLatestNo = cachePayload.latestDrawNo;
          validCache = true;
        } catch (_) {
          validCache = false;
        }
      }

      if (validCache && cacheLatestNo >= assetLatestNo) {
        _parseAndLoadJson(cachedJson!);
        _isOfflineFallback = false;
      } else if (assetJson != null) {
        _parseAndLoadJson(assetJson);
        _isOfflineFallback = true;
        // Persist newer bundled asset into cache so stored metadata stays consistent
        await prefs.setString(_prefsKeyCachedDraws, assetJson);
        if (_latestDrawNo != null) {
          await prefs.setInt(_prefsKeyLatestDrawNo, _latestDrawNo!);
        }
        if (_lastUpdatedDate != null) {
          await prefs.setString(_prefsKeyLastUpdated, _lastUpdatedDate!);
        }
      } else {
        _draws = [];
      }
    } catch (_) {
      await _loadFromAssetBundle();
    } finally {
      _isLoading = false;
      notifyListeners();
    }

    // Trigger non-blocking background sync check
    _scheduleBackgroundSync();
  }

  void _scheduleBackgroundSync() {
    Future.delayed(const Duration(seconds: 2), () {
      syncRemoteDraws(silent: true);
    });
  }

  /// Loads bundled official draw history from asset bundle.
  Future<void> _loadFromAssetBundle() async {
    try {
      final assetString =
          await rootBundle.loadString('assets/data/draws_history.json');
      _parseAndLoadJson(assetString);
      _isOfflineFallback = true;
    } catch (_) {
      _draws = [];
    }
  }

  /// Parses JSON string into [Draw] objects and loads into [matchingEngine].
  void _parseAndLoadJson(String jsonString) {
    final Map<String, dynamic> data = jsonDecode(jsonString);
    final payload = DrawsPayload.fromJson(data);

    _draws = payload.draws;
    _latestDrawNo = payload.latestDrawNo;
    _lastUpdatedDate = payload.lastUpdated;

    // Sort descending by drawNumber (latest draw first)
    _draws.sort((a, b) => b.drawNumber.compareTo(a.drawNumber));

    // Rebuild O(1) matching engine inverted index & HashSet
    matchingEngine.loadDraws(_draws);
  }

  /// Manually loads a raw JSON string (useful for testing or direct file import).
  void loadRawJson(String jsonString) {
    _parseAndLoadJson(jsonString);
    notifyListeners();
  }

  /// Updates the remote sync URL (e.g. user-hosted GitHub repo, Supabase, or Firebase).
  Future<void> setRemoteSyncUrl(String url) async {
    _syncUrl = url.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKeySyncUrl, _syncUrl);
    notifyListeners();
  }

  /// Resets remote sync URL to default.
  Future<void> resetDefaultSyncUrl() async {
    await setRemoteSyncUrl(defaultRemoteUrl);
  }

  /// Adds a cache-busting timestamp query parameter to avoid stale CDN responses.
  Uri _buildSyncUri(String rawUrl) {
    final uri = Uri.parse(rawUrl);
    final params = Map<String, String>.from(uri.queryParameters);
    params['t'] = DateTime.now().millisecondsSinceEpoch.toString();
    return uri.replace(queryParameters: params);
  }

  /// Syncs with the remote JSON endpoint (auto-updated from Bangladesh Bank).
  /// - If `remoteLatestNo > localLatestNo`: saves the new winning list(s) and returns `newDrawsFound: true`.
  /// - If `remoteLatestNo <= localLatestNo`: reports clearly that no new winning list has been added (`newDrawsFound: false`).
  /// - If offline or error: safely keeps local cached draws and reports `success: false`.
  Future<SyncResult> syncRemoteDraws({
    bool silent = false,
    bool forceRefresh = false,
    String? customUrl,
  }) async {
    if (_isLoading) {
      return SyncResult(
        success: false,
        newDrawsFound: false,
        drawsCount: _draws.length,
        latestDrawNo: latestDrawNo,
        message: 'Sync already in progress...',
        messageBn: 'সিঙ্ক প্রক্রিয়া ইতিমধ্যে চলমান আছে...',
      );
    }

    _isLoading = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final targetUrl = customUrl ?? _syncUrl;
      final requestUri = _buildSyncUri(targetUrl);

      final response = await http
          .get(
            requestUri,
            headers: const {
              'Cache-Control': 'no-cache',
              'Pragma': 'no-cache',
            },
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 200) {
        final body = utf8.decode(response.bodyBytes);
        final Map<String, dynamic> data = jsonDecode(body);
        final remotePayload = DrawsPayload.fromJson(data);

        final remoteLatestNo = remotePayload.latestDrawNo;
        final localLatestNo = _latestDrawNo ?? 0;
        final previousDrawNumbers = _draws.map((d) => d.drawNumber).toSet();

        _lastSyncTime = DateTime.now();
        _isOfflineFallback = false;

        final hasNewDraw = remoteLatestNo > localLatestNo ||
            remotePayload.draws.any((d) => !previousDrawNumbers.contains(d.drawNumber) && d.drawNumber > localLatestNo) ||
            _draws.isEmpty;

        if (hasNewDraw) {
          final addedDrawNos = remotePayload.draws
              .where((d) => !previousDrawNumbers.contains(d.drawNumber))
              .map((d) => d.drawNumber)
              .toList()
            ..sort();

          _parseAndLoadJson(body);

          await prefs.setString(_prefsKeyCachedDraws, body);
          await prefs.setInt(_prefsKeyLatestDrawNo, remoteLatestNo);
          await prefs.setString(_prefsKeyLastUpdated, remotePayload.lastUpdated);
          await prefs.setString(_prefsKeyLastSyncTime, _lastSyncTime!.toIso8601String());

          final drawLabelEn = addedDrawNos.isNotEmpty
              ? addedDrawNos.map((n) => '#$n').join(', ')
              : '#$remoteLatestNo';
          final drawLabelBn = addedDrawNos.isNotEmpty
              ? addedDrawNos.map((n) => '#${DigitNormalizer.toBengaliDigits(n.toString())}').join(', ')
              : '#${DigitNormalizer.toBengaliDigits(remoteLatestNo.toString())}';
          final countBn = DigitNormalizer.toBengaliDigits(_draws.length.toString());

          return SyncResult(
            success: true,
            newDrawsFound: true,
            latestDrawNo: remoteLatestNo,
            addedDrawNumbers: addedDrawNos,
            drawsCount: _draws.length,
            message: 'New prize bond winning list added! Draw $drawLabelEn (${_draws.length} active draws).',
            messageBn: 'নতুন প্রাইজ বন্ডের উইনিং লিস্ট যুক্ত হয়েছে! ড্র $drawLabelBn (মোট $countBnটি ড্র সক্রিয়)।',
          );
        } else {
          // If forceRefresh was explicitly requested (e.g. changing endpoint URL),
          // refresh cache silently without falsely claiming a new draw arrived.
          if (forceRefresh) {
            _parseAndLoadJson(body);
            await prefs.setString(_prefsKeyCachedDraws, body);
            await prefs.setInt(_prefsKeyLatestDrawNo, remoteLatestNo);
            await prefs.setString(_prefsKeyLastUpdated, remotePayload.lastUpdated);
          }

          await prefs.setString(_prefsKeyLastSyncTime, _lastSyncTime!.toIso8601String());

          final localNoBn = DigitNormalizer.toBengaliDigits(localLatestNo.toString());
          return SyncResult(
            success: true,
            newDrawsFound: false,
            latestDrawNo: localLatestNo,
            drawsCount: _draws.length,
            message: 'No new prize bond winning list has been added. Latest: Draw #$localLatestNo.',
            messageBn: 'নতুন কোনো প্রাইজ বন্ডের উইনিং লিস্ট অ্যাড হয়নি। সর্বশেষ ড্র: #$localNoBn।',
          );
        }
      } else {
        _isOfflineFallback = true;
        return SyncResult(
          success: false,
          newDrawsFound: false,
          isOffline: false,
          latestDrawNo: latestDrawNo,
          drawsCount: _draws.length,
          message: 'Server returned HTTP ${response.statusCode}. Showing cached draw results.',
          messageBn: 'সার্ভার থেকে তথ্য পাওয়া যায়নি (HTTP ${response.statusCode})। সংরক্ষিত ফলাফল দেখানো হচ্ছে।',
        );
      }
    } catch (_) {
      _isOfflineFallback = true;
      return SyncResult(
        success: false,
        newDrawsFound: false,
        isOffline: true,
        latestDrawNo: latestDrawNo,
        drawsCount: _draws.length,
        message: 'No internet connection. Showing locally cached draw results.',
        messageBn: 'ইন্টারনেট সংযোগ নেই। অফলাইনে সংরক্ষিত ফলাফল দেখানো হচ্ছে।',
      );
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Returns the latest draw in the system.
  Draw? get latestDraw => _draws.isNotEmpty ? _draws.first : null;
}

class SyncResult {
  final bool success;
  final bool newDrawsFound;
  final bool isOffline;
  final int? latestDrawNo;
  final List<int> addedDrawNumbers;
  final int drawsCount;
  final String message;
  final String messageBn;

  SyncResult({
    required this.success,
    this.newDrawsFound = false,
    this.isOffline = false,
    this.latestDrawNo,
    this.addedDrawNumbers = const [],
    required this.drawsCount,
    required this.message,
    String? messageBn,
  }) : messageBn = messageBn ?? message;

  String localizedMessage(bool isBangla) => isBangla ? messageBn : message;
}
