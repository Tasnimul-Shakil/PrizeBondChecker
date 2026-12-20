import 'package:flutter/material.dart';
import '../../services/locale_service.dart';
import '../../services/theme_service.dart';
import '../../services/update_service.dart';
import '../../widgets/developer_about_dialog.dart';

/// Screen explaining Bangladesh Bank Prize Bond rules, draw schedule,
/// taxation, app updates, and developer info with full 3-theme & bilingual support.
class RulesScreen extends StatefulWidget {
  const RulesScreen({super.key});

  @override
  State<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends State<RulesScreen> {
  bool _isCheckingUpdate = false;
  final ThemeService _theme = ThemeService();

  Future<void> _handleCheckUpdate() async {
    if (_isCheckingUpdate) return;
    final locale = LocaleService();
    setState(() => _isCheckingUpdate = true);

    final info = await UpdateService.checkForUpdate();
    if (!mounted) return;
    setState(() => _isCheckingUpdate = false);

    if (info != null && info.hasUpdate) {
      await UpdateService.showUpdateDialog(context, info, isBangla: locale.isBangla);
    } else if (info != null && !info.hasUpdate) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _theme.successColor,
          content: Text(
            locale.isBangla
                ? 'আপনি সর্বশেষ ভার্সন (v${UpdateService.currentVersion}) ব্যবহার করছেন!'
                : 'You are already on the latest version (v${UpdateService.currentVersion})!',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _theme.warningColor,
          content: Text(
            locale.isBangla
                ? 'এই মুহূর্তে আপডেট চেক করা যায়নি। ইন্টারনেট সংযোগ পরীক্ষা করুন।'
                : 'Could not check for updates right now. Please check your internet connection.',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = LocaleService();

    return AnimatedBuilder(
      animation: Listenable.merge([locale, _theme]),
      builder: (context, _) {
        final isBn = locale.isBangla;

        return Scaffold(
          backgroundColor: _theme.scaffoldColor,
          appBar: AppBar(
            backgroundColor: _theme.scaffoldColor,
            elevation: 0,
            titleSpacing: 54,
            title: Text(
              locale.t('guide_title'),
              style: TextStyle(fontWeight: FontWeight.bold, color: _theme.textPrimary),
            ),
            actions: [
              IconButton(
                icon: Icon(Icons.info_outline_rounded, color: _theme.accentColor),
                tooltip: isBn ? 'ডেভেলপার ও তথ্য' : 'Developer & About',
                onPressed: () => DeveloperAboutDialog.show(context),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // App Brand Header Card
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: _theme.heroGradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: _theme.heroBorderColor),
                ),
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset(
                        'assets/images/app_logo.png',
                        width: 54,
                        height: 54,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            Icon(Icons.stars_rounded, color: _theme.accentColor, size: 46),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            locale.t('app_name'),
                            style: TextStyle(
                              color: _theme.heroTextColor,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            locale.t('guide_bb_title'),
                            style: TextStyle(
                              color: _theme.heroSubTextColor,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Quick Actions: Check Update & Developer/Buy Me a Coffee
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: _handleCheckUpdate,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                        decoration: BoxDecoration(
                          color: _theme.surfaceColor,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: _theme.borderColor),
                        ),
                        child: Row(
                          children: [
                            _isCheckingUpdate
                                ? SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: _theme.accentColor,
                                    ),
                                  )
                                : Icon(Icons.system_update_rounded,
                                    color: _theme.accentColor, size: 22),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                isBn ? 'আপডেট চেক' : 'Check Update',
                                style: TextStyle(
                                  color: _theme.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      onTap: () => DeveloperAboutDialog.show(context),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE2136E).withOpacity(_theme.isLight ? 0.10 : 0.14),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE2136E).withOpacity(0.45)),
                        ),
                        child: Row(
                          children: [
                            const Text('☕', style: TextStyle(fontSize: 18)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                isBn ? 'ডেভেলপার / কফি' : 'Developer & Coffee',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: _theme.textPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              _buildInfoCard(
                icon: Icons.info_outline_rounded,
                title: locale.t('rule_1_title'),
                description: locale.t('rule_1_desc'),
              ),
              const SizedBox(height: 12),
              _buildInfoCard(
                icon: Icons.calendar_today_rounded,
                title: locale.t('rule_2_title'),
                description: locale.t('rule_2_desc'),
              ),
              const SizedBox(height: 12),
              _buildInfoCard(
                icon: Icons.timer_rounded,
                title: locale.t('rule_3_title'),
                description: locale.t('rule_3_desc'),
              ),
              const SizedBox(height: 12),
              _buildInfoCard(
                icon: Icons.receipt_long_rounded,
                title: locale.t('rule_4_title'),
                description: locale.t('rule_4_desc'),
              ),
              const SizedBox(height: 12),
              _buildInfoCard(
                icon: Icons.category_rounded,
                title: locale.t('rule_5_title'),
                description: locale.t('rule_5_desc'),
              ),
              const SizedBox(height: 22),

              Center(
                child: InkWell(
                  onTap: () => DeveloperAboutDialog.show(context),
                  borderRadius: BorderRadius.circular(14),
                  child: Column(
                    children: [
                      Text(
                        'M. Tasnimul Hoque • BanditXLive',
                        style: TextStyle(
                          color: _theme.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: _theme.surfaceColor,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _theme.borderColor),
                        ),
                        child: Text(
                          'v${UpdateService.currentVersion} (Build 18)',
                          style: TextStyle(
                            color: _theme.accentColor,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInfoCard({
    required IconData icon,
    required String title,
    required String description,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _theme.surfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _theme.borderColor),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: _theme.accentSoftColor,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, color: _theme.accentColor, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: _theme.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 14.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            description,
            style: TextStyle(color: _theme.textSecondary, fontSize: 13, height: 1.55),
          ),
        ],
      ),
    );
  }
}
