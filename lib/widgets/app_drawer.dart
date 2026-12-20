import 'package:flutter/material.dart';
import '../services/gemini_ocr_service.dart';
import '../services/locale_service.dart';
import '../services/theme_service.dart';
import '../services/update_service.dart';
import 'developer_about_dialog.dart';

/// Left Hamburger Drawer containing Language toggle, 3-Theme selector,
/// Check for Updates (with red dot when an update is available), and About Developer.
class AppDrawer extends StatelessWidget {
  final bool hasUpdate;
  final VoidCallback onCheckUpdate;

  const AppDrawer({
    super.key,
    required this.hasUpdate,
    required this.onCheckUpdate,
  });

  @override
  Widget build(BuildContext context) {
    final locale = LocaleService();
    final theme = ThemeService();
    final gemini = GeminiOcrService();

    return AnimatedBuilder(
      animation: Listenable.merge([locale, theme, gemini]),
      builder: (context, _) {
        final isBn = locale.isBangla;
        final isLight = theme.isLight;
        final textColor = isLight ? const Color(0xFF1E1B18) : Colors.white;
        final subColor = isLight ? const Color(0xFF5D554B) : Colors.white60;
        final cardBg = isLight ? const Color(0xFFE4DFD5) : Colors.white.withOpacity(0.05);
        final borderCol = isLight ? Colors.black12 : Colors.white10;
        final accent = theme.accentColor;

        return Drawer(
          backgroundColor: theme.surfaceColor,
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: borderCol)),
                  ),
                  child: Row(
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
                              color: accent,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.stars, color: Colors.white),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              locale.t('app_name'),
                              style: TextStyle(
                                color: textColor,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'v${UpdateService.currentVersion} • BanditXLive',
                              style: TextStyle(
                                color: accent,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      // Language Toggle
                      _sectionLabel(isBn ? 'ভাষা (Language)' : 'Language', subColor),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: borderCol),
                        ),
                        child: Row(
                          children: [
                            _segmentBtn(
                              label: 'বাংলা',
                              selected: isBn,
                              accent: accent,
                              textColor: textColor,
                              onTap: () => locale.setLanguage(AppLanguage.bangla),
                            ),
                            _segmentBtn(
                              label: 'English',
                              selected: !isBn,
                              accent: accent,
                              textColor: textColor,
                              onTap: () => locale.setLanguage(AppLanguage.english),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      // 3-Theme Selector
                      _sectionLabel(isBn ? 'থিম (Theme)' : 'Theme', subColor),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: borderCol),
                        ),
                        child: Row(
                          children: [
                            _segmentBtn(
                              label: isBn ? 'ডার্ক' : 'Dark',
                              selected: theme.isDark,
                              accent: const Color(0xFFEA883E),
                              textColor: textColor,
                              onTap: () => theme.setTheme(AppThemeMode.dark),
                            ),
                            _segmentBtn(
                              label: isBn ? 'লাইট' : 'Light',
                              selected: theme.isLight,
                              accent: const Color(0xFFB84A16),
                              textColor: textColor,
                              onTap: () => theme.setTheme(AppThemeMode.light),
                            ),
                            _segmentBtn(
                              label: isBn ? 'নিয়ন' : 'Neon',
                              selected: theme.isNeon,
                              accent: const Color(0xFF1EE3FF),
                              textColor: textColor,
                              onTap: () => theme.setTheme(AppThemeMode.neon),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Optional Gemini AI Vision OCR Settings
                      _drawerTile(
                        icon: Icons.auto_awesome_rounded,
                        iconColor: gemini.isReady ? theme.successColor : accent,
                        title: isBn ? 'AI ভিশন স্ক্যান (অপশনাল)' : 'AI Vision OCR (Optional)',
                        subtitle: gemini.isReady
                            ? (isBn ? 'সক্রিয় • নির্ভুল ৯/১ শনাক্তকরণ' : 'Active • High-accuracy 9/1 reading')
                            : (isBn ? 'অফলাইন ML Kit চলছে (ট্যাপ করে সেট করুন)' : 'Using offline ML Kit (tap to set key)'),
                        trailing: Icon(Icons.chevron_right, color: subColor, size: 20),
                        textColor: textColor,
                        subColor: gemini.isReady ? theme.successColor : subColor,
                        cardBg: cardBg,
                        borderCol: borderCol,
                        onTap: () {
                          Navigator.pop(context);
                          GeminiOcrService.showSettingsDialog(context);
                        },
                      ),
                      const SizedBox(height: 10),

                      // Check for Updates (with red dot if update available)
                      _drawerTile(
                        icon: Icons.system_update,
                        iconColor: accent,
                        title: isBn ? 'আপডেট চেক করুন' : 'Check for Updates',
                        subtitle: hasUpdate
                            ? (isBn ? 'নতুন ভার্সন পাওয়া গেছে!' : 'New version available!')
                            : (isBn
                                ? 'বর্তমান ভার্সন v${UpdateService.currentVersion}'
                                : 'Current v${UpdateService.currentVersion}'),
                        trailing: hasUpdate
                            ? Container(
                                width: 10,
                                height: 10,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFFF3B30),
                                  shape: BoxShape.circle,
                                ),
                              )
                            : Icon(Icons.chevron_right, color: subColor, size: 20),
                        textColor: textColor,
                        subColor: hasUpdate ? const Color(0xFFFF5252) : subColor,
                        cardBg: cardBg,
                        borderCol: borderCol,
                        onTap: () {
                          Navigator.pop(context);
                          onCheckUpdate();
                        },
                      ),
                      const SizedBox(height: 10),

                      // About Developer
                      _drawerTile(
                        icon: Icons.person_outline,
                        iconColor: const Color(0xFFE2136E),
                        title: isBn ? 'ডেভেলপার পরিচিতি' : 'About Developer',
                        subtitle: 'M. Tasnimul Hoque • ☕ Buy Me a Coffee',
                        trailing: Icon(Icons.chevron_right, color: subColor, size: 20),
                        textColor: textColor,
                        subColor: subColor,
                        cardBg: cardBg,
                        borderCol: borderCol,
                        onTap: () {
                          Navigator.pop(context);
                          DeveloperAboutDialog.show(context);
                        },
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    '© 2026 M. Tasnimul Hoque (BanditXLive)',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: subColor, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _sectionLabel(String label, Color color) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11.5,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  Widget _segmentBtn({
    required String label,
    required bool selected,
    required Color accent,
    required Color textColor,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? accent : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: selected ? (accent.computeLuminance() > 0.5 ? Colors.black : Colors.white) : textColor,
              fontSize: 12,
              fontWeight: selected ? FontWeight.bold : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _drawerTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required Widget trailing,
    required Color textColor,
    required Color subColor,
    required Color cardBg,
    required Color borderCol,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderCol),
        ),
        child: Row(
          children: [
            Icon(icon, color: iconColor, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: textColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(color: subColor, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }
}
