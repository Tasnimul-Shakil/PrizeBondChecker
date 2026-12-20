import 'package:flutter/material.dart';
import '../../services/locale_service.dart';
import '../../services/update_service.dart';
import '../../widgets/developer_about_dialog.dart';

/// Screen explaining Bangladesh Bank Prize Bond rules, draw schedule,
/// taxation, app updates, and developer info with bilingual Bangla/English support.
class RulesScreen extends StatefulWidget {
  const RulesScreen({super.key});

  @override
  State<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends State<RulesScreen> {
  bool _isCheckingUpdate = false;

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
          backgroundColor: const Color(0xFF006A4E),
          content: Text(
            locale.isBangla
                ? 'আপনি সর্বশেষ ভার্সন (v${UpdateService.currentVersion}) ব্যবহার করছেন!'
                : 'You are already on the latest version (v${UpdateService.currentVersion})!',
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.amber.shade900,
          content: Text(
            locale.isBangla
                ? 'এই মুহূর্তে আপডেট চেক করা যায়নি। ইন্টারনেট সংযোগ পরীক্ষা করুন।'
                : 'Could not check for updates right now. Please check your internet connection.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = LocaleService();

    return AnimatedBuilder(
      animation: locale,
      builder: (context, _) {
        final isBn = locale.isBangla;

        return Scaffold(
          backgroundColor: const Color(0xFF0B192C),
          appBar: AppBar(
            backgroundColor: const Color(0xFF0B192C),
            elevation: 0,
            titleSpacing: 52,
            title: Text(
              locale.t('guide_title'),
              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.info_outline, color: Color(0xFFD4AF37)),
                tooltip: isBn ? 'ডেভেলপার ও তথ্য' : 'Developer & About',
                onPressed: () => DeveloperAboutDialog.show(context),
              ),
              const LanguageToggleButton(),
              const SizedBox(width: 4),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // App Brand Header Card
              Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF006A4E), Color(0xFF131D2A)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF006A4E)),
                ),
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset(
                        'assets/images/app_logo.png',
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.stars, color: Color(0xFFD4AF37), size: 48),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            locale.t('app_name'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            locale.t('guide_bb_title'),
                            style: const TextStyle(
                              color: Color(0xFFFFF176),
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

              // Quick Actions: Check for Update & Developer/Buy Me a Coffee
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: _handleCheckUpdate,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF131D2A),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFF006A4E).withOpacity(0.7)),
                        ),
                        child: Row(
                          children: [
                            _isCheckingUpdate
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Color(0xFF00FF66),
                                    ),
                                  )
                                : const Icon(Icons.system_update, color: Color(0xFF00FF66), size: 22),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                isBn ? 'আপডেট চেক' : 'Check Update',
                                style: const TextStyle(
                                  color: Colors.white,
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
                          color: const Color(0xFFE2136E).withOpacity(0.14),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE2136E).withOpacity(0.5)),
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
                                style: const TextStyle(
                                  color: Colors.white,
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
                icon: Icons.info_outline,
                title: locale.t('rule_1_title'),
                description: locale.t('rule_1_desc'),
              ),
              const SizedBox(height: 12),
              _buildInfoCard(
                icon: Icons.calendar_today,
                title: locale.t('rule_2_title'),
                description: locale.t('rule_2_desc'),
              ),
              const SizedBox(height: 12),
              _buildInfoCard(
                icon: Icons.timer,
                title: locale.t('rule_3_title'),
                description: locale.t('rule_3_desc'),
              ),
              const SizedBox(height: 12),
              _buildInfoCard(
                icon: Icons.receipt_long,
                title: locale.t('rule_4_title'),
                description: locale.t('rule_4_desc'),
              ),
              const SizedBox(height: 12),
              _buildInfoCard(
                icon: Icons.category,
                title: locale.t('rule_5_title'),
                description: locale.t('rule_5_desc'),
              ),
              const SizedBox(height: 20),

              Center(
                child: InkWell(
                  onTap: () => DeveloperAboutDialog.show(context),
                  borderRadius: BorderRadius.circular(14),
                  child: Column(
                    children: [
                      const Text(
                        'M. Tasnimul Hoque • BanditXLive',
                        style: TextStyle(
                          color: Colors.white60,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: const Text(
                          'v${UpdateService.currentVersion} (Build 13)',
                          style: TextStyle(
                            color: Color(0xFFD4AF37),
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
        color: const Color(0xFF131D2A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: const Color(0xFFD4AF37), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            description,
            style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
          ),
        ],
      ),
    );
  }
}
