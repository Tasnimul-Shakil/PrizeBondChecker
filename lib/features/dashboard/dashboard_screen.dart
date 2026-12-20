import 'package:flutter/material.dart';
import '../../core/digit_normalizer.dart';
import '../../core/matching_engine.dart';
import '../../models/bond.dart';
import '../../services/draw_service.dart';
import '../../services/locale_service.dart';
import '../../services/theme_service.dart';
import '../../services/wallet_service.dart';
import '../wallet/manual_add_modal.dart';

class DashboardScreen extends StatefulWidget {
  final WalletService walletService;
  final DrawService drawService;
  final MatchingEngine matchingEngine;
  final VoidCallback onOpenScanner;
  final VoidCallback onOpenWallet;
  final VoidCallback onOpenDraws;

  const DashboardScreen({
    super.key,
    required this.walletService,
    required this.drawService,
    required this.matchingEngine,
    required this.onOpenScanner,
    required this.onOpenWallet,
    required this.onOpenDraws,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  WalletMatchSummary? _summary;
  final LocaleService _locale = LocaleService();
  final ThemeService _theme = ThemeService();

  @override
  void initState() {
    super.initState();
    _recalculateSummary();
  }

  void _recalculateSummary() {
    final summary = widget.matchingEngine.checkAllBonds(widget.walletService.bonds);
    setState(() {
      _summary = summary;
    });
  }

  void _openManualAdd() async {
    final res = await showModalBottomSheet<Bond>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ManualAddModal(
        walletService: widget.walletService,
        onOpenScanner: widget.onOpenScanner,
      ),
    );

    if (res != null) {
      _recalculateSummary();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: _theme.accentColor,
            content: Text(
              _locale.t('bond_added_msg'),
              style: TextStyle(color: _theme.accentOnColor, fontWeight: FontWeight.bold),
            ),
          ),
        );
      }
    }
  }

  void _showAllResultsModal() {
    _recalculateSummary();
    final summary = _summary;
    final winningBonds = summary?.winningBonds ?? [];

    showModalBottomSheet(
      context: context,
      backgroundColor: _theme.surfaceColor,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (_, scrollController) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: _theme.borderColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(
                        winningBonds.isNotEmpty ? Icons.emoji_events_rounded : Icons.verified_rounded,
                        color: winningBonds.isNotEmpty ? _theme.successColor : _theme.accentColor,
                        size: 28,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          winningBonds.isNotEmpty
                              ? _locale.t('modal_winning_title')
                              : _locale.t('modal_no_win_title'),
                          style: TextStyle(
                            color: _theme.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _theme.surfaceElevated,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _theme.borderColor),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildModalStat(
                          _locale.t('total_bonds'),
                          _locale.formatNumber(widget.walletService.count),
                        ),
                        Container(width: 1, height: 28, color: _theme.borderColor),
                        _buildModalStat(
                          _locale.t('winning_bonds'),
                          _locale.formatNumber(winningBonds.length),
                          valueColor: _theme.successColor,
                        ),
                        Container(width: 1, height: 28, color: _theme.borderColor),
                        _buildModalStat(
                          _locale.t('total_won'),
                          _locale.formatCurrency(summary?.totalPrizeAmount ?? 0.0),
                          valueColor: _theme.accentColor,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (winningBonds.isEmpty) ...[
                    Expanded(
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.sentiment_satisfied_alt_rounded,
                                color: _theme.textMuted, size: 54),
                            const SizedBox(height: 12),
                            Text(
                              _locale.t('modal_checked_msg'),
                              textAlign: TextAlign.center,
                              style: TextStyle(color: _theme.textSecondary, fontSize: 13),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _locale.t('modal_better_luck'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _theme.accentColor,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ] else ...[
                    Expanded(
                      child: ListView.builder(
                        controller: scrollController,
                        itemCount: winningBonds.length,
                        itemBuilder: (ctx, i) {
                          final bond = winningBonds[i];
                          final matches = widget.matchingEngine.checkBond(bond);
                          if (matches.isEmpty) return const SizedBox();
                          final firstMatch = matches.first;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: _theme.successColor.withOpacity(0.10),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: _theme.successColor.withOpacity(0.45)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: _theme.successColor,
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                      child: Text(
                                        _locale.isBangla
                                            ? DigitNormalizer.toBengaliDigits(bond.displayName)
                                            : bond.displayName,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      _locale.formatCurrency(firstMatch.prizeAmount),
                                      style: TextStyle(
                                        color: _theme.accentColor,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  '${_locale.isBangla ? firstMatch.tierNameBn : firstMatch.tierName} • ${_locale.t('draw_no')}${_locale.formatNumber(firstMatch.drawNumber)}',
                                  style: TextStyle(
                                    color: _theme.successColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${_locale.t('net_receivable')}: ${_locale.formatCurrency(firstMatch.netPrizeAmount)} (${_locale.t('tax_20')})',
                                  style: TextStyle(color: _theme.textSecondary, fontSize: 11),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _theme.accentColor,
                        foregroundColor: _theme.accentOnColor,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(
                        _locale.t('close'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildModalStat(String label, String value, {Color? valueColor}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            color: valueColor ?? _theme.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(color: _theme.textMuted, fontSize: 10.5)),
      ],
    );
  }

  Future<void> _syncAndRecalculate() async {
    final messenger = ScaffoldMessenger.of(context);
    final res = await widget.drawService.syncRemoteDraws();
    _recalculateSummary();
    if (!mounted) return;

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

  @override
  Widget build(BuildContext context) {
    final bondsCount = widget.walletService.count;
    final totalInvestment = widget.walletService.totalPortfolioValue;

    return AnimatedBuilder(
      animation: Listenable.merge([_locale, _theme, widget.drawService]),
      builder: (context, _) {
        final summary = widget.matchingEngine.checkAllBonds(widget.walletService.bonds);
        final winningAmount = summary.totalPrizeAmount;
        final winningCount = summary.winningBondsCount;
        final latestDraw = widget.drawService.latestDraw;

        return Scaffold(
          backgroundColor: _theme.scaffoldColor,
          appBar: AppBar(
            backgroundColor: _theme.scaffoldColor,
            elevation: 0,
            titleSpacing: 54,
            title: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset(
                    'assets/images/app_logo.png',
                    width: 30,
                    height: 30,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: _theme.accentSoftColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(Icons.stars_rounded, color: _theme.accentColor, size: 18),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _locale.t('app_name'),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: _theme.textPrimary,
                      fontSize: 17,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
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
                onPressed: widget.drawService.isLoading ? null : _syncAndRecalculate,
              ),
              const SizedBox(width: 6),
            ],
          ),
          body: RefreshIndicator(
            color: _theme.accentColor,
            backgroundColor: _theme.surfaceColor,
            onRefresh: _syncAndRecalculate,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                // 1. Modern Fintech Hero Portfolio Card
                _buildHeroCard(
                  totalInvestment: totalInvestment,
                  bondsCount: bondsCount,
                  winningAmount: winningAmount,
                  winningCount: winningCount,
                ),
                const SizedBox(height: 14),

                // 2. Primary CTA Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _theme.accentColor,
                      foregroundColor: _theme.accentOnColor,
                      elevation: _theme.isNeon ? 8 : 0,
                      shadowColor: _theme.accentColor.withOpacity(0.45),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _showAllResultsModal,
                    icon: const Icon(Icons.verified_rounded, size: 20),
                    label: Text(
                      _locale.t('check_all_bonds'),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 22),

                // 3. Quick Actions
                Text(
                  _locale.t('quick_actions'),
                  style: TextStyle(
                    color: _theme.textPrimary,
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                _buildQuickActionsGrid(),
                const SizedBox(height: 22),

                // 4. Latest Official Draw Card
                if (latestDraw != null) ...[
                  _buildLatestDrawCard(latestDraw),
                  const SizedBox(height: 22),
                ],

                // 5. Recent Bonds Header & List
                Row(
                  children: [
                    Text(
                      _locale.t('recent_bonds'),
                      style: TextStyle(
                        color: _theme.textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: widget.onOpenWallet,
                      child: Text(
                        _locale.t('see_all'),
                        style: TextStyle(
                          color: _theme.accentColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                _buildRecentBondsList(),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeroCard({
    required int totalInvestment,
    required int bondsCount,
    required double winningAmount,
    required int winningCount,
  }) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: _theme.heroGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _theme.heroBorderColor, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: _theme.isLight
                ? _theme.accentColor.withOpacity(0.18)
                : _theme.accentColor.withOpacity(_theme.isNeon ? 0.18 : 0.09),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _locale.t('total_investment'),
                    style: TextStyle(
                      color: _theme.heroSubTextColor,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _locale.formatCurrency(totalInvestment.toDouble()),
                    style: TextStyle(
                      color: _theme.heroTextColor,
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white.withOpacity(0.18)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.confirmation_number_rounded, color: _theme.accentColor, size: 15),
                    const SizedBox(width: 6),
                    Text(
                      '${_locale.formatNumber(bondsCount)} ${_locale.isBangla ? 'টি বন্ড' : 'Bonds'}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(height: 1, color: Colors.white.withOpacity(0.12)),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildMiniMetric(
                label: _locale.t('winning_bonds'),
                value: _locale.formatNumber(winningCount),
                color: winningCount > 0 ? _theme.successColor : Colors.white,
              ),
              _buildMiniMetric(
                label: _locale.t('total_won'),
                value: _locale.formatCurrency(winningAmount),
                color: _theme.isLight ? Colors.white : _theme.accentColor,
                alignEnd: true,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMiniMetric({
    required String label,
    required String value,
    required Color color,
    bool alignEnd = false,
  }) {
    return Column(
      crossAxisAlignment: alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: _theme.heroSubTextColor, fontSize: 11.5),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Widget _buildQuickActionsGrid() {
    return Row(
      children: [
        Expanded(
          child: _buildActionTile(
            icon: Icons.camera_alt_rounded,
            title: _locale.t('scan_bonds_action'),
            subtitle: _locale.t('scan_bonds_sub'),
            iconColor: _theme.accentColor,
            onTap: widget.onOpenScanner,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildActionTile(
            icon: Icons.add_circle_outline_rounded,
            title: _locale.t('add_bond_action'),
            subtitle: _locale.t('add_bond_sub'),
            iconColor: _theme.secondaryAccentColor,
            onTap: _openManualAdd,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildActionTile(
            icon: Icons.emoji_events_outlined,
            title: _locale.t('draw_results_action'),
            subtitle: _locale.t('draw_results_sub'),
            iconColor: _theme.successColor,
            onTap: widget.onOpenDraws,
          ),
        ),
      ],
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: _theme.surfaceColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _theme.borderColor),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: iconColor.withOpacity(_theme.isLight ? 0.12 : 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: _theme.textPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: _theme.textMuted, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLatestDrawCard(dynamic draw) {
    return InkWell(
      onTap: widget.onOpenDraws,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: _theme.surfaceColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _theme.borderColor),
        ),
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: _theme.accentSoftColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.campaign_rounded, color: _theme.accentColor, size: 24),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_locale.t('latest_draw')}: ${_locale.t('draw_no')}${_locale.formatNumber(draw.drawNumber)}',
                    style: TextStyle(
                      color: _theme.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${_locale.t('draw_date')}: ${draw.drawDate.toIso8601String().substring(0, 10)} • ${_locale.isBangla ? "১ম পুরস্কার ৬ লাখ" : "1st Prize 6L"} • ${_locale.formatNumber(widget.drawService.draws.length)}${_locale.isBangla ? "টি ড্র সক্রিয়" : " active"}',
                    style: TextStyle(color: _theme.textSecondary, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: _theme.textMuted, size: 22),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentBondsList() {
    final recent = widget.walletService.bonds.take(4).toList();

    if (recent.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: _theme.surfaceColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _theme.borderColor),
        ),
        child: Center(
          child: Text(
            '${_locale.t('no_bonds_dash')}\n${_locale.t('no_bonds_dash_sub')}',
            textAlign: TextAlign.center,
            style: TextStyle(color: _theme.textMuted, fontSize: 12.5, height: 1.5),
          ),
        ),
      );
    }

    return Column(
      children: recent.map((bond) {
        final matches = widget.matchingEngine.checkBond(bond);
        final isWinner = matches.isNotEmpty;

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: isWinner ? _theme.successColor.withOpacity(0.10) : _theme.surfaceColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isWinner ? _theme.successColor.withOpacity(0.55) : _theme.borderColor,
            ),
          ),
          child: ListTile(
            dense: true,
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isWinner
                    ? _theme.successColor.withOpacity(0.18)
                    : _theme.accentSoftColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isWinner ? Icons.emoji_events_rounded : Icons.confirmation_number_rounded,
                color: isWinner ? _theme.successColor : _theme.accentColor,
                size: 19,
              ),
            ),
            title: Text(
              _locale.isBangla ? DigitNormalizer.toBengaliDigits(bond.displayName) : bond.displayName,
              style: TextStyle(
                color: _theme.textPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 14,
                letterSpacing: 0.5,
              ),
            ),
            subtitle: Text(
              isWinner
                  ? '${_locale.isBangla ? "বিজয়ী" : "Won"} ${_locale.formatCurrency(matches.first.prizeAmount)} • ${_locale.t("draw_no")}${_locale.formatNumber(matches.first.drawNumber)}'
                  : (_locale.isBangla ? '১০০ টাকা প্রাইজ বন্ড' : '৳100 Prize Bond'),
              style: TextStyle(
                color: isWinner ? _theme.successColor : _theme.textMuted,
                fontSize: 11.5,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
