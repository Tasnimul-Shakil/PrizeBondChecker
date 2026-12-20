import 'dart:io';
import 'package:flutter/material.dart';
import '../../core/digit_normalizer.dart';
import '../../core/matching_engine.dart';
import '../../models/bond.dart';
import '../../models/draw.dart';
import '../../services/document_cropper_service.dart';
import '../../services/draw_service.dart';
import '../../services/locale_service.dart';
import '../../services/theme_service.dart';
import '../../services/wallet_service.dart';
import '../../widgets/motion_widgets.dart';
import '../wallet/manual_add_modal.dart';

enum _BondListFilter { all, winningOnly }

/// Minimalist unified Home + Wallet screen ("আমার বন্ড" / "My Bonds").
/// Eliminates confusion between Home and Wallet: shows portfolio summary,
/// Scan / Add actions, search, filters, and all saved bonds in one place.
class MyBondsScreen extends StatefulWidget {
  final WalletService walletService;
  final DrawService drawService;
  final MatchingEngine matchingEngine;
  final VoidCallback onOpenScanner;
  final VoidCallback onOpenDraws;

  const MyBondsScreen({
    super.key,
    required this.walletService,
    required this.drawService,
    required this.matchingEngine,
    required this.onOpenScanner,
    required this.onOpenDraws,
  });

  @override
  State<MyBondsScreen> createState() => _MyBondsScreenState();
}

class _MyBondsScreenState extends State<MyBondsScreen> {
  final TextEditingController _searchController = TextEditingController();
  final LocaleService _locale = LocaleService();
  final ThemeService _theme = ThemeService();
  _BondListFilter _filter = _BondListFilter.all;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Bond> _getFilteredBonds() {
    final rawQuery = _searchController.text.trim();
    final queryEn = DigitNormalizer.toEnglishDigits(rawQuery).toLowerCase();

    return widget.walletService.bonds.where((bond) {
      if (queryEn.isNotEmpty) {
        final matchesSerial = bond.serialNumber.contains(queryEn);
        final matchesTag = bond.tags.any((t) => t.toLowerCase().contains(queryEn));
        if (!matchesSerial && !matchesTag) return false;
      }
      if (_filter == _BondListFilter.winningOnly) {
        if (widget.matchingEngine.checkBond(bond).isEmpty) return false;
      }
      return true;
    }).toList();
  }

  Future<void> _syncDrawsAndCheck() async {
    final messenger = ScaffoldMessenger.of(context);
    final res = await widget.drawService.syncRemoteDraws();
    if (!mounted) return;
    setState(() {});

    final Color bg;
    final IconData icon;
    if (!res.success) {
      bg = _theme.warningColor;
      icon = Icons.cloud_off_rounded;
    } else if (res.newDrawsFound) {
      bg = _theme.successColor;
      icon = Icons.celebration_rounded;
    } else {
      bg = _theme.surfaceElevated;
      icon = Icons.info_outline_rounded;
    }
    final fg = (!res.success || res.newDrawsFound) ? Colors.white : _theme.textPrimary;

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: bg,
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

  void _openManualAdd() async {
    final res = await showModalBottomSheet<Bond>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ManualAddModal(
        walletService: widget.walletService,
        onOpenScanner: widget.onOpenScanner,
      ),
    );

    if (res != null && mounted) {
      setState(() {});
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

  void _showFullImageDialog(String imagePath) {
    showDialog(
      context: context,
      builder: (ctx) {
        String currentPath = imagePath;
        int imgKey = 0;
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return Dialog(
              backgroundColor: _theme.surfaceColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: _theme.borderColor),
              ),
              insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: _theme.accentColor,
                            backgroundColor: _theme.accentSoftColor,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.rotate_right_rounded, size: 18),
                          label: Text(_locale.isBangla ? 'ঘোরান' : 'Rotate'),
                          onPressed: () async {
                            final rotated =
                                await DocumentCropperService().rotateImageFile(currentPath, 90);
                            PaintingBinding.instance.imageCache.clear();
                            PaintingBinding.instance.imageCache.clearLiveImages();
                            setDialogState(() {
                              currentPath = rotated;
                              imgKey++;
                            });
                            setState(() {});
                          },
                        ),
                        const Spacer(),
                        IconButton(
                          icon: Icon(Icons.close_rounded, color: _theme.textPrimary),
                          onPressed: () => Navigator.pop(dialogCtx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(dialogCtx).size.height * 0.65,
                      ),
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.all(6),
                      child: InteractiveViewer(
                        minScale: 0.8,
                        maxScale: 4.0,
                        child: Image.file(
                          File(currentPath),
                          key: ValueKey('my_bonds_img_$imgKey'),
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _locale.isBangla
                          ? 'জুম করতে পিঞ্চ করুন • প্রয়োজন হলে ঘোরান'
                          : 'Pinch to zoom • Tap Rotate if needed',
                      style: TextStyle(color: _theme.textMuted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showBondDetails(Bond bond, List<PrizeMatchResult> matches) {
    final hasImage = bond.imagePath != null && File(bond.imagePath!).existsSync();

    showModalBottomSheet(
      context: context,
      backgroundColor: _theme.surfaceColor,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: _theme.borderColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              if (hasImage) ...[
                GestureDetector(
                  onTap: () => _showFullImageDialog(bond.imagePath!),
                  child: AspectRatio(
                    aspectRatio: 1.75,
                    child: Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _theme.accentColor.withOpacity(0.45)),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: Image.file(File(bond.imagePath!), fit: BoxFit.contain),
                      ),
                    ),
                  ),
                ),
              ],
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _locale.isBangla
                              ? DigitNormalizer.toBengaliDigits(bond.displayName)
                              : bond.displayName,
                          style: TextStyle(
                            color: _theme.textPrimary,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.5,
                          ),
                        ),
                        Text(
                          'EN: ${bond.serialNumber}',
                          style: TextStyle(color: _theme.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.delete_outline_rounded, color: _theme.dangerColor),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      final ok = await _confirmDelete(bond);
                      if (ok == true) {
                        await widget.walletService.deleteBond(bond.id);
                        if (mounted) setState(() {});
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (matches.isNotEmpty)
                ...matches.map(
                  (m) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: _theme.successColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _theme.successColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              _locale.isBangla ? m.tierNameBn : m.tierName,
                              style: TextStyle(
                                color: _theme.successColor,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              _locale.formatCurrency(m.prizeAmount),
                              style: TextStyle(
                                color: _theme.accentColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_locale.t("draw_no")}${_locale.formatNumber(m.drawNumber)} • ${m.drawDate.toIso8601String().substring(0, 10)}',
                          style: TextStyle(color: _theme.textSecondary, fontSize: 12),
                        ),
                        Text(
                          '${_locale.t("net_receivable")}: ${_locale.formatCurrency(m.netPrizeAmount)} (${_locale.t("tax_20")})',
                          style: TextStyle(color: _theme.textMuted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: _theme.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _theme.borderColor),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline_rounded, color: _theme.textMuted, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _locale.t('no_win_in_8'),
                          style: TextStyle(color: _theme.textSecondary, fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
            ],
          ),
        );
      },
    );
  }

  Future<bool?> _confirmDelete(Bond bond) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _theme.surfaceColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          _locale.t('delete_confirm_title'),
          style: TextStyle(color: _theme.textPrimary, fontWeight: FontWeight.bold),
        ),
        content: Text(
          '${_locale.t('delete_confirm_msg')} ${_locale.isBangla ? DigitNormalizer.toBengaliDigits(bond.displayName) : bond.displayName}?',
          style: TextStyle(color: _theme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_locale.t('cancel'), style: TextStyle(color: _theme.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _theme.dangerColor,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_locale.t('delete')),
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
        final isBn = _locale.isBangla;
        final allBonds = widget.walletService.bonds;
        final filtered = _getFilteredBonds();
        final summary = widget.matchingEngine.checkAllBonds(allBonds);
        final latestDraw = widget.drawService.latestDraw;

        return Scaffold(
          backgroundColor: _theme.scaffoldColor,
          appBar: AppBar(
            backgroundColor: _theme.scaffoldColor,
            elevation: 0,
            titleSpacing: 54,
            title: Text(
              isBn ? 'আমার প্রাইজ বন্ড' : 'My Prize Bonds',
              style: TextStyle(
                color: _theme.textPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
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
                tooltip: isBn ? 'নতুন ড্র সিঙ্ক করুন' : 'Sync New Draws',
                onPressed: widget.drawService.isLoading ? null : _syncDrawsAndCheck,
              ),
              const SizedBox(width: 6),
            ],
          ),
          body: RefreshIndicator(
            color: _theme.accentColor,
            backgroundColor: _theme.surfaceColor,
            onRefresh: _syncDrawsAndCheck,
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      // 1. Minimalist Hero Portfolio Card
                      FadeSlideIn(
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: _theme.heroGradient,
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: _theme.heroBorderColor, width: 1.2),
                          ),
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _locale.t('total_investment'),
                                          style: TextStyle(
                                            color: _theme.heroSubTextColor,
                                            fontSize: 12,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          _locale.formatCurrency(
                                            widget.walletService.totalPortfolioValue.toDouble(),
                                          ),
                                          style: TextStyle(
                                            color: _theme.heroTextColor,
                                            fontSize: 28,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -0.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 11,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withOpacity(0.12),
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          '${_locale.formatNumber(allBonds.length)} ${isBn ? "টি বন্ড" : "Bonds"}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      if (latestDraw != null)
                                        GestureDetector(
                                          onTap: widget.onOpenDraws,
                                          child: Text(
                                            '${_locale.t("draw_no")}${_locale.formatNumber(latestDraw.drawNumber)} • ${isBn ? "সিঙ্কড" : "Synced"}',
                                            style: TextStyle(
                                              color: _theme.heroSubTextColor,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Container(height: 1, color: Colors.white.withOpacity(0.12)),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '${_locale.t("winning_bonds")}: ${_locale.formatNumber(summary.winningBondsCount)}',
                                    style: TextStyle(
                                      color: summary.winningBondsCount > 0
                                          ? _theme.successColor
                                          : _theme.heroSubTextColor,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${_locale.t("total_won")}: ${_locale.formatCurrency(summary.totalPrizeAmount)}',
                                    style: TextStyle(
                                      color: _theme.isLight ? Colors.white : _theme.accentColor,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 2. Clean 2-Button Primary Actions (Scan / Add)
                      FadeSlideIn(
                        delayMs: 60,
                        child: Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: TapScale(
                                onTap: widget.onOpenScanner,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  decoration: BoxDecoration(
                                    color: _theme.accentColor,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.document_scanner_rounded,
                                        color: _theme.accentOnColor,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        isBn ? 'বন্ড স্ক্যান করুন' : 'Scan Bond',
                                        style: TextStyle(
                                          color: _theme.accentOnColor,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: TapScale(
                                onTap: _openManualAdd,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  decoration: BoxDecoration(
                                    color: _theme.surfaceColor,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: _theme.borderColor),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.add_rounded,
                                        color: _theme.textPrimary,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        isBn ? 'লিখে যোগ' : 'Add',
                                        style: TextStyle(
                                          color: _theme.textPrimary,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // 3. Search Bar
                      TextField(
                        controller: _searchController,
                        style: TextStyle(color: _theme.textPrimary),
                        decoration: InputDecoration(
                          hintText: _locale.t('search_bonds'),
                          hintStyle: TextStyle(color: _theme.textMuted, fontSize: 13.5),
                          prefixIcon: Icon(Icons.search_rounded, color: _theme.textMuted),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: Icon(Icons.clear_rounded, color: _theme.textMuted),
                                  onPressed: () => _searchController.clear(),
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
                      ),
                      const SizedBox(height: 10),

                      // 4. Filter Chips + Count
                      Row(
                        children: [
                          FilterChip(
                            label: Text(_locale.t('filter_all')),
                            selected: _filter == _BondListFilter.all,
                            onSelected: (_) => setState(() => _filter = _BondListFilter.all),
                            showCheckmark: false,
                            backgroundColor: _theme.surfaceColor,
                            selectedColor: _theme.accentColor,
                            side: BorderSide(
                              color: _filter == _BondListFilter.all
                                  ? _theme.accentColor
                                  : _theme.borderColor,
                            ),
                            labelStyle: TextStyle(
                              color: _filter == _BondListFilter.all
                                  ? _theme.accentOnColor
                                  : _theme.textSecondary,
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilterChip(
                            avatar: Icon(
                              Icons.emoji_events_rounded,
                              size: 15,
                              color: _filter == _BondListFilter.winningOnly
                                  ? _theme.accentOnColor
                                  : _theme.secondaryAccentColor,
                            ),
                            label: Text(_locale.t('filter_winning')),
                            selected: _filter == _BondListFilter.winningOnly,
                            onSelected: (s) => setState(
                              () => _filter = s ? _BondListFilter.winningOnly : _BondListFilter.all,
                            ),
                            showCheckmark: false,
                            backgroundColor: _theme.surfaceColor,
                            selectedColor: _theme.accentColor,
                            side: BorderSide(
                              color: _filter == _BondListFilter.winningOnly
                                  ? _theme.accentColor
                                  : _theme.borderColor,
                            ),
                            labelStyle: TextStyle(
                              color: _filter == _BondListFilter.winningOnly
                                  ? _theme.accentOnColor
                                  : _theme.textSecondary,
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                          ),
                          const Spacer(),
                          if (allBonds.isNotEmpty)
                            Text(
                              '${_locale.formatNumber(filtered.length)}/${_locale.formatNumber(allBonds.length)}',
                              style: TextStyle(
                                color: _theme.textMuted,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ]),
                  ),
                ),

                // 5. Bonds List or Minimal Empty State
                if (filtered.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.confirmation_number_outlined,
                              size: 56,
                              color: _theme.textMuted.withOpacity(0.5),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              allBonds.isEmpty
                                  ? (isBn ? 'এখনো কোনো বন্ড যোগ করা হয়নি' : 'No bonds added yet')
                                  : (isBn ? 'কোনো বন্ড পাওয়া যায়নি' : 'No matching bonds'),
                              style: TextStyle(
                                color: _theme.textPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              isBn
                                  ? 'উপরের "বন্ড স্ক্যান করুন" বাটনে চাপ দিয়ে শুরু করুন'
                                  : 'Tap "Scan Bond" above to add your first prize bond',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: _theme.textMuted, fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 92),
                    sliver: SliverList.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (ctx, i) {
                        final bond = filtered[i];
                        final matches = widget.matchingEngine.checkBond(bond);
                        final isWinner = matches.isNotEmpty;
                        final hasImage =
                            bond.imagePath != null && File(bond.imagePath!).existsSync();

                        return FadeSlideIn(
                          delayMs: (i < 8 ? i : 8) * 35,
                          offsetY: 10,
                          child: TapScale(
                            onTap: () => _showBondDetails(bond, matches),
                            child: Container(
                              decoration: BoxDecoration(
                                color: isWinner
                                    ? _theme.successColor.withOpacity(0.10)
                                    : _theme.surfaceColor,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isWinner
                                      ? _theme.successColor.withOpacity(0.55)
                                      : _theme.borderColor,
                                ),
                              ),
                              child: ListTile(
                                contentPadding:
                                    const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                                leading: hasImage
                                    ? GestureDetector(
                                        onTap: () => _showFullImageDialog(bond.imagePath!),
                                        child: Container(
                                          width: 58,
                                          height: 38,
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(7),
                                            border: Border.all(
                                              color: _theme.accentColor.withOpacity(0.45),
                                            ),
                                          ),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(6),
                                            child: Image.file(
                                              File(bond.imagePath!),
                                              fit: BoxFit.cover,
                                            ),
                                          ),
                                        ),
                                      )
                                    : CircleAvatar(
                                        backgroundColor: isWinner
                                            ? _theme.successColor.withOpacity(0.18)
                                            : _theme.accentSoftColor,
                                        child: Icon(
                                          isWinner
                                              ? Icons.emoji_events_rounded
                                              : Icons.confirmation_number_rounded,
                                          color: isWinner
                                              ? _theme.successColor
                                              : _theme.accentColor,
                                          size: 20,
                                        ),
                                      ),
                                title: Row(
                                  children: [
                                    Text(
                                      isBn
                                          ? DigitNormalizer.toBengaliDigits(bond.displayName)
                                          : bond.displayName,
                                      style: TextStyle(
                                        color: _theme.textPrimary,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                        letterSpacing: 0.9,
                                      ),
                                    ),
                                    if (isWinner) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _theme.successColor,
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          isBn ? 'বিজয়ী' : 'WINNER',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                subtitle: Text(
                                  isWinner
                                      ? '${isBn ? "বিজয়ী" : "Won"} ${_locale.formatCurrency(matches.first.prizeAmount)} • ${_locale.t("draw_no")}${_locale.formatNumber(matches.first.drawNumber)}'
                                      : '${bond.serialNumber} • ${isBn ? "১০০ টাকা প্রাইজ বন্ড" : "৳100 Prize Bond"}',
                                  style: TextStyle(
                                    color: isWinner ? _theme.successColor : _theme.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                                trailing: Icon(
                                  Icons.chevron_right_rounded,
                                  color: _theme.textMuted,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
