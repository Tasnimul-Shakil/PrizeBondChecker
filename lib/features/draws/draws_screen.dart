import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/digit_normalizer.dart';
import '../../services/draw_service.dart';
import '../../services/locale_service.dart';
import '../../services/theme_service.dart';

class DrawsScreen extends StatefulWidget {
  final DrawService drawService;

  const DrawsScreen({super.key, required this.drawService});

  @override
  State<DrawsScreen> createState() => _DrawsScreenState();
}

class _DrawsScreenState extends State<DrawsScreen> {
  int _selectedDrawIndex = 0;
  final TextEditingController _searchController = TextEditingController();
  String? _searchResultFeedback;
  final LocaleService _locale = LocaleService();
  final ThemeService _theme = ThemeService();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _searchWinningNumber() {
    final query = DigitNormalizer.normalizeSerial(_searchController.text);
    if (query == null) {
      setState(() {
        _searchResultFeedback = _locale.isBangla
            ? 'খুঁজতে সঠিক ৭-সংখ্যার নম্বর দিন।'
            : 'Enter a valid 7-digit number to search.';
      });
      return;
    }

    final matches = widget.drawService.matchingEngine.checkSerialString(query);
    setState(() {
      if (matches.isNotEmpty) {
        final m = matches.first;
        final displaySerial = _locale.isBangla ? DigitNormalizer.toBengaliDigits(query) : query;
        final tier = _locale.isBangla ? m.tierNameBn : m.tierName;
        final prize = _locale.formatCurrency(m.prizeAmount);
        final drawNum = _locale.formatNumber(m.drawNumber);

        _searchResultFeedback = _locale.isBangla
            ? '🎉 অভিনন্দন! $displaySerial নম্বরটি $drawNum নম্বর ড্রয়ে $tier ($prize) জিতেছে!'
            : '🎉 WINNER! $query won $tier ($prize) in Draw #$drawNum!';
      } else {
        final displaySerial = _locale.isBangla ? DigitNormalizer.toBengaliDigits(query) : query;
        _searchResultFeedback = _locale.isBangla
            ? '❌ $displaySerial নম্বরটি সাম্প্রতিক ৮টি ড্রয়ের কোনোটিতে বিজয়ী হয়নি।'
            : '❌ $query was not drawn in any of the active 8 draws (2-year window).';
      }
    });
  }

  Future<void> _syncDraws({bool forceRefresh = false}) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: _theme.surfaceElevated,
        duration: const Duration(seconds: 2),
        content: Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: _theme.accentColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _locale.isBangla
                    ? 'নতুন প্রাইজ বন্ডের উইনিং লিস্ট যাচাই করা হচ্ছে...'
                    : 'Checking for new prize bond winning lists...',
                style: TextStyle(color: _theme.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );

    final res = await widget.drawService.syncRemoteDraws(forceRefresh: forceRefresh);
    if (mounted) {
      setState(() {
        if (res.newDrawsFound) {
          _selectedDrawIndex = 0;
        }
      });

      final Color bgColor;
      final IconData icon;
      if (!res.success) {
        bgColor = _theme.warningColor;
        icon = Icons.cloud_off_rounded;
      } else if (res.newDrawsFound) {
        bgColor = _theme.successColor;
        icon = Icons.celebration_rounded;
      } else {
        bgColor = _theme.surfaceElevated;
        icon = Icons.info_outline_rounded;
      }
      final fg = (!res.success || res.newDrawsFound) ? Colors.white : _theme.textPrimary;

      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: bgColor,
          duration: const Duration(seconds: 4),
          content: Row(
            children: [
              Icon(icon, color: fg, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  res.localizedMessage(_locale.isBangla),
                  style: TextStyle(color: fg, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
      );
    }
  }

  void _openSyncSettingsDialog() {
    final urlController = TextEditingController(text: widget.drawService.currentSyncUrl);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _theme.surfaceColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: _theme.borderColor),
        ),
        title: Row(
          children: [
            Icon(Icons.settings_suggest_rounded, color: _theme.accentColor),
            const SizedBox(width: 8),
            Text(
              _locale.isBangla ? 'ড্র সিঙ্ক সেটিংস' : 'Draw Sync Endpoint',
              style: TextStyle(color: _theme.textPrimary, fontSize: 18),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _locale.isBangla
                  ? 'বাংলাদেশ ব্যাংকের সর্বশেষ ড্র ফলাফল স্বয়ংক্রিয়ভাবে পেতে রিমোট JSON লিঙ্ক:'
                  : 'Configure the remote JSON endpoint used to fetch official Bangladesh Bank draw updates:',
              style: TextStyle(color: _theme.textSecondary, fontSize: 12, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: urlController,
              style: TextStyle(color: _theme.textPrimary, fontSize: 13),
              decoration: InputDecoration(
                labelText: 'Remote JSON URL',
                labelStyle: TextStyle(color: _theme.accentColor, fontSize: 12),
                hintText: 'https://...',
                hintStyle: TextStyle(color: _theme.textMuted),
                filled: true,
                fillColor: _theme.surfaceElevated,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await widget.drawService.resetDefaultSyncUrl();
              if (mounted) {
                _syncDraws(forceRefresh: true);
              }
            },
            child: Text(
              _locale.isBangla ? 'ডিফল্ট রিসেট' : 'Reset Default',
              style: TextStyle(color: _theme.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _theme.accentColor,
              foregroundColor: _theme.accentOnColor,
            ),
            onPressed: () async {
              final newUrl = urlController.text.trim();
              if (newUrl.isNotEmpty) {
                Navigator.pop(ctx);
                await widget.drawService.setRemoteSyncUrl(newUrl);
                if (mounted) {
                  _syncDraws(forceRefresh: true);
                }
              }
            },
            child: Text(_locale.isBangla ? 'সংরক্ষণ ও সিঙ্ক' : 'Save & Sync'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_locale, _theme, widget.drawService]),
      builder: (context, _) {
        final currentDraws = widget.drawService.draws;
        final currentActive =
            currentDraws.isNotEmpty && _selectedDrawIndex < currentDraws.length
                ? currentDraws[_selectedDrawIndex]
                : (currentDraws.isNotEmpty ? currentDraws.first : null);
        final isOffline = widget.drawService.isOfflineFallback;
        final syncedTime = widget.drawService.lastSyncTime;
        final totalNumbers = widget.drawService.totalWinningNumbers;
        final syncedText = syncedTime != null
            ? DateFormat('d MMM, h:mm a').format(syncedTime)
            : (_locale.isBangla ? 'অফলাইন ডেটাবেস' : 'Offline Database');

        return Scaffold(
          backgroundColor: _theme.scaffoldColor,
          appBar: AppBar(
            backgroundColor: _theme.scaffoldColor,
            elevation: 0,
            titleSpacing: 54,
            title: Text(
              _locale.t('draws_title'),
              style: TextStyle(fontWeight: FontWeight.bold, color: _theme.textPrimary),
            ),
            actions: [
              IconButton(
                icon: Icon(Icons.tune_rounded, color: _theme.textSecondary),
                tooltip: _locale.isBangla ? 'সিঙ্ক সেটিংস' : 'Endpoint Settings',
                onPressed: _openSyncSettingsDialog,
              ),
              IconButton(
                icon: widget.drawService.isLoading
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _theme.accentColor,
                        ),
                      )
                    : Icon(Icons.sync_rounded, color: _theme.accentColor),
                tooltip: _locale.isBangla ? 'নতুন ড্র সিঙ্ক করুন' : 'Sync New Draws',
                onPressed: widget.drawService.isLoading ? null : () => _syncDraws(),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: currentDraws.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _locale.isBangla ? 'কোনো ড্র তথ্য পাওয়া যায়নি।' : 'No official draws loaded.',
                        style: TextStyle(color: _theme.textSecondary),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _theme.accentColor,
                          foregroundColor: _theme.accentOnColor,
                        ),
                        onPressed: () => _syncDraws(),
                        icon: const Icon(Icons.sync_rounded, size: 18),
                        label: Text(_locale.t('sync_now')),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    // Sync Status Banner
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        decoration: BoxDecoration(
                          color: _theme.surfaceColor,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isOffline
                                ? _theme.warningColor.withOpacity(0.45)
                                : _theme.borderColor,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isOffline ? Icons.cloud_off_rounded : Icons.cloud_done_rounded,
                              color: isOffline ? _theme.warningColor : _theme.successColor,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${_locale.t('latest_draw')}: ${_locale.t('draw_no')}${_locale.formatNumber(currentDraws.first.drawNumber)}',
                                    style: TextStyle(
                                      color: _theme.textPrimary,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    '${_locale.t('last_checked')}: $syncedText',
                                    style: TextStyle(color: _theme.textMuted, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _theme.accentColor,
                                foregroundColor: _theme.accentOnColor,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                              ),
                              onPressed: widget.drawService.isLoading ? null : () => _syncDraws(),
                              icon: widget.drawService.isLoading
                                  ? SizedBox(
                                      width: 13,
                                      height: 13,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: _theme.accentOnColor,
                                      ),
                                    )
                                  : const Icon(Icons.sync_rounded, size: 15),
                              label: Text(
                                _locale.t('sync_now'),
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Search Bar
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              style: TextStyle(color: _theme.textPrimary),
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                hintText: _locale.isBangla
                                    ? '৭-সংখ্যার নম্বর লিখে ফলাফল খুঁজুন...'
                                    : 'Search 7-digit number in active draws...',
                                hintStyle: TextStyle(color: _theme.textMuted, fontSize: 13),
                                prefixIcon: Icon(Icons.search_rounded, color: _theme.textMuted),
                                suffixIcon: _searchController.text.isNotEmpty
                                    ? IconButton(
                                        icon: Icon(Icons.clear_rounded, color: _theme.textMuted),
                                        onPressed: () {
                                          _searchController.clear();
                                          setState(() => _searchResultFeedback = null);
                                        },
                                      )
                                    : null,
                                filled: true,
                                fillColor: _theme.surfaceColor,
                                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide(color: _theme.borderColor),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide(color: _theme.borderColor),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide(color: _theme.accentColor, width: 1.4),
                                ),
                              ),
                              onSubmitted: (_) => _searchWinningNumber(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _theme.accentColor,
                              foregroundColor: _theme.accentOnColor,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: _searchWinningNumber,
                            child: Text(
                              _locale.isBangla ? 'যাচাই' : 'Check',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (_searchResultFeedback != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _searchResultFeedback!.contains('🎉')
                              ? _theme.successColor.withOpacity(0.14)
                              : _theme.dangerColor.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _searchResultFeedback!.contains('🎉')
                                ? _theme.successColor
                                : _theme.dangerColor,
                          ),
                        ),
                        child: Text(
                          _searchResultFeedback!,
                          style: TextStyle(
                            color: _theme.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),

                    // Draw Horizontal Selector Chips
                    Container(
                      height: 52,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: currentDraws.length,
                        itemBuilder: (ctx, i) {
                          final d = currentDraws[i];
                          final isSelected = i == _selectedDrawIndex;
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: ChoiceChip(
                              label: Text(
                                '${_locale.t('draw_no')}${_locale.formatNumber(d.drawNumber)}',
                                style: TextStyle(
                                  color: isSelected ? _theme.accentOnColor : _theme.textSecondary,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                ),
                              ),
                              selected: isSelected,
                              showCheckmark: false,
                              selectedColor: _theme.accentColor,
                              backgroundColor: _theme.surfaceColor,
                              side: BorderSide(
                                color: isSelected ? _theme.accentColor : _theme.borderColor,
                              ),
                              onSelected: (_) => setState(() => _selectedDrawIndex = i),
                            ),
                          );
                        },
                      ),
                    ),

                    // Active Draw Summary Header
                    if (currentActive != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        child: Container(
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: _theme.surfaceColor,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _theme.borderColor),
                          ),
                          child: Row(
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${_locale.t('draw_no')}${_locale.formatNumber(currentActive.drawNumber)} • ${DateFormat('d MMMM yyyy').format(currentActive.drawDate)}',
                                    style: TextStyle(
                                      color: _theme.accentColor,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${_locale.isBangla ? "এই ড্রয়ে বিজয়ী সংখ্যা:" : "Winners in this draw:"} ${_locale.formatNumber(currentActive.totalWinnersCount)} • ${_locale.isBangla ? "মোট সক্রিয়:" : "Total indexed:"} ${_locale.formatNumber(totalNumbers)}',
                                    style: TextStyle(color: _theme.textMuted, fontSize: 11.5),
                                  ),
                                ],
                              ),
                              const Spacer(),
                            ],
                          ),
                        ),
                      ),

                    // Prize Numbers List
                    Expanded(
                      child: currentActive == null
                          ? const SizedBox()
                          : ListView(
                              padding: const EdgeInsets.all(16),
                              children: [
                                _buildPrizeCard(
                                  tierName: _locale.t('prize_1st'),
                                  amount: _locale.isBangla ? '৳৬,০০,০০০' : '৳6,00,000',
                                  numbers: currentActive.firstPrize,
                                  accentColor: _theme.accentColor,
                                  highlightBg: true,
                                ),
                                const SizedBox(height: 12),
                                _buildPrizeCard(
                                  tierName: _locale.t('prize_2nd'),
                                  amount: _locale.isBangla ? '৳৩,২৫,০০০' : '৳3,25,000',
                                  numbers: currentActive.secondPrize,
                                  accentColor: _theme.successColor,
                                ),
                                const SizedBox(height: 12),
                                _buildPrizeCard(
                                  tierName: _locale.t('prize_3rd'),
                                  amount: _locale.isBangla ? '৳১,০০,০০০' : '৳1,00,000',
                                  numbers: currentActive.thirdPrize,
                                  accentColor: _theme.secondaryAccentColor,
                                ),
                                const SizedBox(height: 12),
                                _buildPrizeCard(
                                  tierName: _locale.t('prize_4th'),
                                  amount: _locale.isBangla ? '৳৫০,০০০' : '৳50,000',
                                  numbers: currentActive.fourthPrize,
                                  accentColor: _theme.warningColor,
                                ),
                                const SizedBox(height: 12),
                                _buildPrizeCard(
                                  tierName: _locale.t('prize_5th'),
                                  amount: _locale.isBangla ? '৳১০,০০০' : '৳10,000',
                                  numbers: currentActive.fifthPrize,
                                  accentColor: _theme.textSecondary,
                                ),
                              ],
                            ),
                    ),
                  ],
                ),
        );
      },
    );
  }

  Widget _buildPrizeCard({
    required String tierName,
    required String amount,
    required List<String> numbers,
    required Color accentColor,
    bool highlightBg = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: highlightBg ? accentColor.withOpacity(_theme.isLight ? 0.10 : 0.12) : _theme.surfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: highlightBg ? accentColor.withOpacity(0.45) : _theme.borderColor,
        ),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tierName,
                  style: TextStyle(
                    color: accentColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: _theme.surfaceElevated,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  amount,
                  style: TextStyle(
                    color: _theme.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
          Divider(color: _theme.borderColor, height: 18),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: numbers.map((n) {
              final display = _locale.isBangla ? DigitNormalizer.toBengaliDigits(n) : n;
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: _theme.surfaceElevated,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: _theme.borderColor),
                ),
                child: Text(
                  display,
                  style: TextStyle(
                    color: _theme.textPrimary,
                    fontFamily: 'monospace',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
