import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_state_provider.dart';
import 'backup_restore_screen.dart';
import 'school_profile_screen.dart';
import 'security_settings_screen.dart';

class ManagementHubScreen extends StatelessWidget {
  const ManagementHubScreen({
    super.key,
    required this.onOpenStudents,
    required this.onOpenSubjects,
    required this.onOpenDocuments,
  });

  final VoidCallback onOpenStudents;
  final VoidCallback onOpenSubjects;
  final VoidCallback onOpenDocuments;

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateProvider>();
    final isBn = appState.isBn;
    final profile = appState.schoolProfile;
    final years = AppConstants.academicYears();
    final logoFile = profile.logoPath != null ? File(profile.logoPath!) : null;
    final hasLogo = logoFile != null && logoFile.existsSync();

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('management', isBn)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          // School header + Quick Language & Academic Year controls
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: hasLogo ? Colors.white : AppTheme.primaryLight,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppTheme.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: hasLogo
                            ? Image.file(logoFile, fit: BoxFit.cover)
                            : const Icon(
                                Icons.school_rounded,
                                color: AppTheme.primary,
                                size: 28,
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile.displayName(isBn),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            if (profile.eiin.trim().isNotEmpty)
                              Text(
                                'EIIN: ${BengaliUtils.formatDigits(profile.eiin.trim(), isBn)}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Divider(height: 1, color: AppTheme.border),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      // Quick language toggle
                      Expanded(
                        flex: 6,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppStrings.t('language', isBn),
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: AppTheme.surface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppTheme.border),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _LangPill(
                                      label: 'বাংলা',
                                      selected: isBn,
                                      onTap: () => appState.setLanguage(true),
                                    ),
                                  ),
                                  Expanded(
                                    child: _LangPill(
                                      label: 'English',
                                      selected: !isBn,
                                      onTap: () => appState.setLanguage(false),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Active academic year picker
                      Expanded(
                        flex: 4,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppStrings.t('year', isBn),
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10),
                              decoration: BoxDecoration(
                                color: AppTheme.surface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppTheme.border),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<int>(
                                  value: years.contains(appState.activeYear)
                                      ? appState.activeYear
                                      : years.last,
                                  isExpanded: true,
                                  style: const TextStyle(
                                    fontFamily: AppConstants.fontFamily,
                                    color: AppTheme.textPrimary,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  items: years
                                      .map(
                                        (y) => DropdownMenuItem<int>(
                                          value: y,
                                          child: Text(
                                            BengaliUtils.formatNumber(y, isBn),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) appState.setActiveYear(v);
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),
          _SectionHeader(
            title: isBn ? 'একাডেমিক ব্যবস্থাপনা' : 'Academic Records',
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                _HubTile(
                  icon: Icons.groups_rounded,
                  iconColor: AppTheme.primary,
                  iconBg: AppTheme.primaryLight,
                  title: AppStrings.t('students', isBn),
                  subtitle: isBn
                      ? 'শিক্ষার্থী যোগ, সম্পাদনা ও Excel/CSV আমদানি'
                      : 'Add, edit, or import students via Excel/CSV',
                  onTap: onOpenStudents,
                ),
                const Divider(height: 1, indent: 68, color: AppTheme.border),
                _HubTile(
                  icon: Icons.menu_book_rounded,
                  iconColor: const Color(0xFF0369A1),
                  iconBg: const Color(0xFFE0F2FE),
                  title: AppStrings.t('subjects', isBn),
                  subtitle: isBn
                      ? 'বিষয় ও পূর্ণমান নির্ধারণ করুন'
                      : 'Configure subjects and mark distributions',
                  onTap: onOpenSubjects,
                ),
                const Divider(height: 1, indent: 68, color: AppTheme.border),
                _HubTile(
                  icon: Icons.document_scanner_rounded,
                  iconColor: const Color(0xFFB45309),
                  iconBg: AppTheme.accentLight,
                  title: AppStrings.t('documents', isBn),
                  subtitle: isBn
                      ? 'স্ক্যানকৃত উত্তরপত্র ও কাগজপত্রের আর্কাইভ'
                      : 'Offline archive of scanned papers & sheets',
                  onTap: onOpenDocuments,
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          _SectionHeader(
            title: isBn ? 'বিদ্যালয় ও সিস্টেম' : 'School & System',
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                _HubTile(
                  icon: Icons.apartment_rounded,
                  iconColor: AppTheme.primary,
                  iconBg: AppTheme.primaryLight,
                  title: AppStrings.t('school_profile', isBn),
                  subtitle: isBn
                      ? 'নাম, ঠিকানা, EIIN, লোগো ও স্বাক্ষর লেবেল'
                      : 'Name, address, EIIN, logo & signature labels',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SchoolProfileScreen(),
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 68, color: AppTheme.border),
                _HubTile(
                  icon: Icons.shield_outlined,
                  iconColor: appState.pinEnabled
                      ? AppTheme.success
                      : AppTheme.textSecondary,
                  iconBg: appState.pinEnabled
                      ? AppTheme.successBg
                      : AppTheme.surface,
                  title: AppStrings.t('security', isBn),
                  subtitle: isBn
                      ? (appState.pinEnabled
                          ? 'পিন লক চালু আছে'
                          : '৪-সংখ্যার পিন ও বায়োমেট্রিক লক সেট করুন')
                      : (appState.pinEnabled
                          ? 'PIN Lock is enabled'
                          : 'Set up 4-digit PIN & biometric unlock'),
                  trailingBadge: appState.pinEnabled
                      ? (isBn ? 'চালু' : 'ON')
                      : (isBn ? 'বন্ধ' : 'OFF'),
                  trailingBadgeColor: appState.pinEnabled
                      ? AppTheme.success
                      : AppTheme.textSecondary,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SecuritySettingsScreen(),
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 68, color: AppTheme.border),
                _HubTile(
                  icon: Icons.backup_rounded,
                  iconColor: const Color(0xFF6D28D9),
                  iconBg: const Color(0xFFEDE9FE),
                  title: AppStrings.t('backup', isBn),
                  subtitle: isBn
                      ? 'অফলাইন .srmbackup ব্যাকআপ তৈরি ও পুনরুদ্ধার'
                      : 'Create & restore verified .srmbackup files',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const BackupRestoreScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: AppTheme.primaryLight.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppTheme.primary.withValues(alpha: 0.18),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.enhanced_encryption_outlined,
                  size: 16,
                  color: AppTheme.primaryDark,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    isBn
                        ? '১০০% অফলাইন • এনক্রিপ্টেড লোকাল স্টোরেজ (SQLCipher)'
                        : '100% Offline • Encrypted Local Storage (SQLCipher)',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primaryDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LangPill extends StatelessWidget {
  const _LangPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppTheme.textSecondary,
        ),
      ),
    );
  }
}

class _HubTile extends StatelessWidget {
  const _HubTile({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailingBadge,
    this.trailingBadgeColor,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? trailingBadge;
  final Color? trailingBadgeColor;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: iconBg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: iconColor, size: 22),
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: AppTheme.textPrimary,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(
          fontSize: 12.5,
          color: AppTheme.textSecondary,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailingBadge != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: (trailingBadgeColor ?? AppTheme.textSecondary)
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                trailingBadge!,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: trailingBadgeColor ?? AppTheme.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          const Icon(
            Icons.chevron_right_rounded,
            color: AppTheme.textSecondary,
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}
