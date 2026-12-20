import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/matching_engine.dart';
import 'features/draws/draws_screen.dart';
import 'features/home/my_bonds_screen.dart';
import 'features/scanner/scanner_screen.dart';
import 'features/settings/rules_screen.dart';
import 'services/draw_service.dart';
import 'services/gemini_ocr_service.dart';
import 'services/locale_service.dart';
import 'services/theme_service.dart';
import 'services/update_service.dart';
import 'services/wallet_service.dart';
import 'widgets/app_drawer.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Set system navigation and status bar style
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF0B192C),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  final matchingEngine = MatchingEngine();
  final drawService = DrawService(engine: matchingEngine);
  final walletService = WalletService();
  final localeService = LocaleService();
  final themeService = ThemeService();
  final geminiOcrService = GeminiOcrService();

  // Initialize offline services and load cached data
  await drawService.initialize();
  await walletService.initialize();
  await localeService.initialize();
  await themeService.initialize();
  await geminiOcrService.initialize();

  // Privacy-safe one-time anonymous install ping (first launch only)
  UpdateService.pingAnonymousInstallOnce();

  runApp(
    PrizeBondApp(
      matchingEngine: matchingEngine,
      drawService: drawService,
      walletService: walletService,
    ),
  );
}

class PrizeBondApp extends StatelessWidget {
  final MatchingEngine matchingEngine;
  final DrawService drawService;
  final WalletService walletService;

  const PrizeBondApp({
    super.key,
    required this.matchingEngine,
    required this.drawService,
    required this.walletService,
  });

  @override
  Widget build(BuildContext context) {
    final themeService = ThemeService();
    return AnimatedBuilder(
      animation: themeService,
      builder: (context, _) {
        return MaterialApp(
          title: 'Bangladesh Prize Bond Scanner',
          debugShowCheckedModeBanner: false,
          theme: themeService.themeData,
          home: MainNavigationShell(
            matchingEngine: matchingEngine,
            drawService: drawService,
            walletService: walletService,
          ),
        );
      },
    );
  }
}

class MainNavigationShell extends StatefulWidget {
  final MatchingEngine matchingEngine;
  final DrawService drawService;
  final WalletService walletService;

  const MainNavigationShell({
    super.key,
    required this.matchingEngine,
    required this.drawService,
    required this.walletService,
  });

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _currentIndex = 0;
  final LocaleService _locale = LocaleService();
  final ThemeService _theme = ThemeService();
  AppUpdateInfo? _availableUpdate;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 700), () {
        if (mounted) {
          GeminiOcrService.showFirstLaunchOnboardingIfNeeded(context);
        }
      });
    });
    Future.delayed(const Duration(seconds: 3), () => _checkForAppUpdate(silent: true));
  }

  Future<void> _checkForAppUpdate({bool silent = false}) async {
    final info = await UpdateService.checkForUpdate();
    if (!mounted) return;
    if (info != null && info.hasUpdate) {
      setState(() => _availableUpdate = info);
      await UpdateService.showUpdateDialog(
        context,
        info,
        isBangla: _locale.isBangla,
      );
    } else if (!silent) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: info != null ? const Color(0xFF006A4E) : Colors.amber.shade900,
          content: Text(
            info != null
                ? (_locale.isBangla
                    ? 'আপনি সর্বশেষ ভার্সন (v${UpdateService.currentVersion}) ব্যবহার করছেন!'
                    : 'You are already on the latest version (v${UpdateService.currentVersion})!')
                : (_locale.isBangla
                    ? 'এই মুহূর্তে আপডেট চেক করা যায়নি।'
                    : 'Could not check for updates right now.'),
          ),
        ),
      );
    }
  }

  void _openScanner() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => ScannerScreen(
          walletService: widget.walletService,
          matchingEngine: widget.matchingEngine,
          autoLaunchDocScanner: false,
        ),
      ),
    ).then((_) {
      setState(() {});
    });
  }

  Future<bool> _showExitConfirmationDialog() async {
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _theme.surfaceColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: _theme.borderColor),
        ),
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/app_logo.png',
                width: 32,
                height: 32,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    Icon(Icons.exit_to_app, color: _theme.accentColor, size: 28),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _locale.t('exit_title'),
                style: TextStyle(
                  color: _theme.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          _locale.t('exit_msg'),
          style: TextStyle(color: _theme.textSecondary, fontSize: 14, height: 1.4),
        ),
        actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              _locale.t('stay'),
              style: TextStyle(color: _theme.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _theme.accentColor,
              foregroundColor: _theme.accentOnColor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_locale.t('exit_btn'), style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    return shouldExit ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      MyBondsScreen(
        walletService: widget.walletService,
        drawService: widget.drawService,
        matchingEngine: widget.matchingEngine,
        onOpenScanner: _openScanner,
        onOpenDraws: () => setState(() => _currentIndex = 1),
      ),
      DrawsScreen(drawService: widget.drawService),
      const RulesScreen(),
    ];

    return AnimatedBuilder(
      animation: Listenable.merge([_locale, _theme]),
      builder: (context, _) {
        final hasUpdate = _availableUpdate?.hasUpdate == true;
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) async {
            if (didPop) return;
            if (_scaffoldKey.currentState?.isDrawerOpen == true) {
              _scaffoldKey.currentState?.closeDrawer();
              return;
            }
            if (_currentIndex != 0) {
              setState(() {
                _currentIndex = 0;
              });
              return;
            }
            final shouldExit = await _showExitConfirmationDialog();
            if (shouldExit) {
              SystemNavigator.pop();
            }
          },
          child: Scaffold(
            key: _scaffoldKey,
            drawer: AppDrawer(
              hasUpdate: hasUpdate,
              onCheckUpdate: () => _checkForAppUpdate(silent: false),
            ),
            body: Stack(
              children: [
                IndexedStack(
                  index: _currentIndex,
                  children: screens,
                ),
                // Minimal floating hamburger menu trigger with optional update red dot
                Positioned(
                  top: MediaQuery.of(context).padding.top + 6,
                  left: 6,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () => _scaffoldKey.currentState?.openDrawer(),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: _theme.surfaceColor,
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(color: _theme.borderColor),
                              ),
                              child: Icon(Icons.menu_rounded, color: _theme.textPrimary, size: 20),
                            ),
                            if (hasUpdate)
                              Positioned(
                                top: -2,
                                right: -2,
                                child: Container(
                                  width: 10,
                                  height: 10,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFFF3B30),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
            floatingActionButton: FloatingActionButton.extended(
              backgroundColor: _theme.accentColor,
              foregroundColor: _theme.accentOnColor,
              elevation: _theme.isNeon ? 10 : 4,
              onPressed: _openScanner,
              icon: const Icon(Icons.document_scanner_rounded, size: 22),
              label: Text(
                _locale.isBangla ? 'স্ক্যান' : 'Scan',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            bottomNavigationBar: BottomAppBar(
              color: _theme.surfaceColor,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              height: 64,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildNavTab(
                    icon: Icons.confirmation_number_rounded,
                    label: _locale.isBangla ? 'আমার বন্ড' : 'My Bonds',
                    index: 0,
                  ),
                  _buildNavTab(
                    icon: Icons.emoji_events_rounded,
                    label: _locale.t('nav_draws'),
                    index: 1,
                  ),
                  _buildNavTab(
                    icon: Icons.menu_book_rounded,
                    label: _locale.t('nav_guide'),
                    index: 2,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildNavTab({
    required IconData icon,
    required String label,
    required int index,
  }) {
    final isSelected = _currentIndex == index;
    return InkWell(
      onTap: () {
        setState(() {
          _currentIndex = index;
        });
      },
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 22,
              color: isSelected ? _theme.accentColor : _theme.textMuted,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? _theme.textPrimary : _theme.textMuted,
                fontSize: 10.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
