import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppThemeMode { dark, light, neon }

/// Persistent 3-theme manager following the BanditXLive Universal App Standards:
/// - Dark:  #0f1014 background, #ea883e warm orange accent
/// - Light: #edeae3 warm cream background, #b84a16 deep terracotta accent
/// - Neon:  #070512 midnight violet background, #1ee3ff cyan & #ff2eb9 magenta glow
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
    final bg = switch (_mode) {
      AppThemeMode.dark => const Color(0xFF0F1014),
      AppThemeMode.light => const Color(0xFFEDEAE3),
      AppThemeMode.neon => const Color(0xFF070512),
    };
    final lightIcons = _mode != AppThemeMode.light;
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: lightIcons ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: bg,
        systemNavigationBarIconBrightness: lightIcons ? Brightness.light : Brightness.dark,
      ),
    );
  }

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

  Color get accentColor => switch (_mode) {
        AppThemeMode.dark => const Color(0xFFEA883E),
        AppThemeMode.light => const Color(0xFFB84A16),
        AppThemeMode.neon => const Color(0xFF1EE3FF),
      };

  Color get secondaryAccentColor => switch (_mode) {
        AppThemeMode.dark => const Color(0xFFD4AF37),
        AppThemeMode.light => const Color(0xFF006A4E),
        AppThemeMode.neon => const Color(0xFFFF2EB9),
      };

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
        iconTheme: IconThemeData(color: isLightMode ? const Color(0xFF1E1B18) : Colors.white),
        titleTextStyle: TextStyle(
          color: isLightMode ? const Color(0xFF1E1B18) : Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
      drawerTheme: DrawerThemeData(backgroundColor: surface),
    );
  }
}
