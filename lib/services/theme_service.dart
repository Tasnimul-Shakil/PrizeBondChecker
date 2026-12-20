import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppThemeMode { dark, light, neon }

/// Persistent 3-theme design system following BanditXLive Universal App Standards:
/// - Dark:  #0f1014 Obsidian bg, #ea883e Warm Orange accent
/// - Light: #edeae3 Warm Cream bg, #b84a16 Deep Terracotta accent
/// - Neon:  #070512 Midnight Violet bg, #1ee3ff Cyan & #ff2eb9 Magenta glow
class ThemeService extends ChangeNotifier {
  static final ThemeService _instance = ThemeService._internal();
  factory ThemeService() => _instance;
  ThemeService._internal();

  static const String _prefKey = 'app_theme_mode_v1';
  AppThemeMode _mode = AppThemeMode.dark;

  AppThemeMode get mode => _mode;

  bool get isLight => _mode == AppThemeMode.light;
  bool get isNeon => _mode == AppThemeMode.neon;
  bool get isDark => _mode == AppThemeMode.dark;

  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'light') {
        _mode = AppThemeMode.light;
      } else if (saved == 'neon') {
        _mode = AppThemeMode.neon;
      } else {
        _mode = AppThemeMode.dark;
      }
      _applySystemUi();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setTheme(AppThemeMode newMode) async {
    if (_mode == newMode) return;
    _mode = newMode;
    _applySystemUi();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, newMode.name);
    } catch (_) {}
  }

  void _applySystemUi() {
    final lightIcons = _mode != AppThemeMode.light;
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: lightIcons ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: surfaceColor,
        systemNavigationBarIconBrightness: lightIcons ? Brightness.light : Brightness.dark,
      ),
    );
  }

  // ---- Core Surface & Background Tokens ----
  Color get scaffoldColor => switch (_mode) {
        AppThemeMode.dark => const Color(0xFF0F1014),
        AppThemeMode.light => const Color(0xFFEDEAE3),
        AppThemeMode.neon => const Color(0xFF070512),
      };

  Color get surfaceColor => switch (_mode) {
        AppThemeMode.dark => const Color(0xFF171920),
        AppThemeMode.light => const Color(0xFFF7F4EE),
        AppThemeMode.neon => const Color(0xFF120C29),
      };

  Color get surfaceElevated => switch (_mode) {
        AppThemeMode.dark => const Color(0xFF20232D),
        AppThemeMode.light => const Color(0xFFE5E0D6),
        AppThemeMode.neon => const Color(0xFF1B133A),
      };

  Color get borderColor => switch (_mode) {
        AppThemeMode.dark => Colors.white.withOpacity(0.08),
        AppThemeMode.light => const Color(0xFF1E1B18).withOpacity(0.10),
        AppThemeMode.neon => const Color(0xFF1EE3FF).withOpacity(0.22),
      };

  // ---- Accent Tokens ----
  Color get accentColor => switch (_mode) {
        AppThemeMode.dark => const Color(0xFFEA883E),
        AppThemeMode.light => const Color(0xFFB84A16),
        AppThemeMode.neon => const Color(0xFF1EE3FF),
      };

  Color get accentOnColor => switch (_mode) {
        AppThemeMode.dark => const Color(0xFF0F1014),
        AppThemeMode.light => Colors.white,
        AppThemeMode.neon => const Color(0xFF070512),
      };

  Color get secondaryAccentColor => switch (_mode) {
        AppThemeMode.dark => const Color(0xFFF4B860),
        AppThemeMode.light => const Color(0xFF8C350E),
        AppThemeMode.neon => const Color(0xFFFF2EB9),
      };

  Color get accentSoftColor => accentColor.withOpacity(isLight ? 0.12 : 0.15);

  // ---- Typography Tokens ----
  Color get textPrimary => switch (_mode) {
        AppThemeMode.dark => const Color(0xFFF5F6F8),
        AppThemeMode.light => const Color(0xFF1E1B18),
        AppThemeMode.neon => const Color(0xFFF6F4FF),
      };

  Color get textSecondary => switch (_mode) {
        AppThemeMode.dark => const Color(0xFFB2B7C4),
        AppThemeMode.light => const Color(0xFF4E473E),
        AppThemeMode.neon => const Color(0xFFB8B0DA),
      };

  Color get textMuted => switch (_mode) {
        AppThemeMode.dark => const Color(0xFF777E8E),
        AppThemeMode.light => const Color(0xFF7A7268),
        AppThemeMode.neon => const Color(0xFF7C72A6),
      };

  // ---- Semantic Status Tokens ----
  Color get successColor => switch (_mode) {
        AppThemeMode.dark => const Color(0xFF22C55E),
        AppThemeMode.light => const Color(0xFF15803D),
        AppThemeMode.neon => const Color(0xFF1EE3FF),
      };

  Color get warningColor => switch (_mode) {
        AppThemeMode.dark => const Color(0xFFF59E0B),
        AppThemeMode.light => const Color(0xFFB45309),
        AppThemeMode.neon => const Color(0xFFFFB84D),
      };

  Color get dangerColor => switch (_mode) {
        AppThemeMode.dark => const Color(0xFFEF4444),
        AppThemeMode.light => const Color(0xFFDC2626),
        AppThemeMode.neon => const Color(0xFFFF2EB9),
      };

  // ---- Modern Fintech Hero Card Gradient ----
  List<Color> get heroGradient => switch (_mode) {
        AppThemeMode.dark => const [Color(0xFF231C18), Color(0xFF191B22)],
        AppThemeMode.light => const [Color(0xFFB84A16), Color(0xFF7D2E0C)],
        AppThemeMode.neon => const [Color(0xFF1B1040), Color(0xFF101B3B)],
      };

  Color get heroBorderColor => switch (_mode) {
        AppThemeMode.dark => const Color(0xFFEA883E).withOpacity(0.35),
        AppThemeMode.light => const Color(0xFFB84A16).withOpacity(0.30),
        AppThemeMode.neon => const Color(0xFF1EE3FF).withOpacity(0.45),
      };

  Color get heroTextColor => Colors.white;
  Color get heroSubTextColor => Colors.white70;

  ThemeData get themeData {
    final primary = accentColor;
    final secondary = secondaryAccentColor;
    final bg = scaffoldColor;
    final surface = surfaceColor;
    final isLightMode = _mode == AppThemeMode.light;

    return ThemeData(
      brightness: isLightMode ? Brightness.light : Brightness.dark,
      scaffoldBackgroundColor: bg,
      primaryColor: primary,
      colorScheme: isLightMode
          ? ColorScheme.light(
              primary: primary,
              secondary: secondary,
              surface: surface,
            )
          : ColorScheme.dark(
              primary: primary,
              secondary: secondary,
              surface: surface,
            ),
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        elevation: 0,
        iconTheme: IconThemeData(color: textPrimary),
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
      drawerTheme: DrawerThemeData(backgroundColor: surface),
      dividerColor: borderColor,
    );
  }
}
