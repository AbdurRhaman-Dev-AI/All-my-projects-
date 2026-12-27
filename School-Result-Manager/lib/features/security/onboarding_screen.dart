import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/services/security_service.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_state_provider.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.onCompleted,
  });

  final VoidCallback onCompleted;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _step1FormKey = GlobalKey<FormState>();
  final _pinFormKey = GlobalKey<FormState>();

  late final TextEditingController _nameBnCtrl;
  late final TextEditingController _nameEnCtrl;
  final _pinCtrl = TextEditingController();
  final _confirmPinCtrl = TextEditingController();

  int _step = 0; // 0 = school & language, 1 = optional PIN, 2 = recovery code shown
  late int _selectedYear;
  bool _enablePin = false;
  bool _enableBiometrics = false;
  bool _canUseBiometrics = false;
  bool _obscurePin = true;
  bool _saving = false;
  bool _recoveryConfirmed = false;
  String? _generatedRecoveryCode;

  @override
  void initState() {
    super.initState();
    final appState = context.read<AppStateProvider>();
    _nameBnCtrl = TextEditingController(text: appState.schoolProfile.nameBn);
    _nameEnCtrl = TextEditingController(text: appState.schoolProfile.nameEn);
    _selectedYear = appState.activeYear;
    _checkBiometrics();
  }

  @override
  void dispose() {
    _nameBnCtrl.dispose();
    _nameEnCtrl.dispose();
    _pinCtrl.dispose();
    _confirmPinCtrl.dispose();
    super.dispose();
  }

  Future<void> _checkBiometrics() async {
    final supported = await SecurityService.instance.canUseBiometrics();
    if (mounted) {
      setState(() => _canUseBiometrics = supported);
    }
  }

  Future<void> _goToStep2() async {
    if (!(_step1FormKey.currentState?.validate() ?? false)) return;
    final appState = context.read<AppStateProvider>();
    final updatedProfile = appState.schoolProfile.copyWith(
      nameBn: _nameBnCtrl.text.trim(),
      nameEn: _nameEnCtrl.text.trim(),
    );
    await appState.updateSchoolProfile(updatedProfile);
    await appState.setActiveYear(_selectedYear);
    if (mounted) {
      setState(() => _step = 1);
    }
  }

  Future<void> _skipPinAndFinish() async {
    setState(() => _saving = true);
    try {
      final appState = context.read<AppStateProvider>();
      await SecurityService.instance.disablePinLock();
      await appState.refreshSecurityFlags();
      await appState.completeOnboarding();
      if (mounted) widget.onCompleted();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _setupPinAndShowRecovery() async {
    if (!(_pinFormKey.currentState?.validate() ?? false)) return;
    final pin = BengaliUtils.toEnglishDigits(_pinCtrl.text.trim());
    setState(() => _saving = true);
    try {
      final code = await SecurityService.instance.setPinAndGenerateRecovery(pin);
      if (_canUseBiometrics && _enableBiometrics) {
        await SecurityService.instance.setBiometricEnabled(true);
      } else {
        await SecurityService.instance.setBiometricEnabled(false);
      }
      if (!mounted) return;
      await context.read<AppStateProvider>().refreshSecurityFlags();
      if (!mounted) return;
      setState(() {
        _generatedRecoveryCode = code;
        _recoveryConfirmed = false;
        _step = 2;
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _finishAfterRecovery() async {
    setState(() => _saving = true);
    try {
      final appState = context.read<AppStateProvider>();
      await appState.refreshSecurityFlags();
      appState.unlockApp();
      await appState.completeOnboarding();
      if (mounted) widget.onCompleted();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateProvider>();
    final isBn = appState.isBn;

    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            // Header & Step indicator
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppTheme.primary,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.school_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppStrings.t('app_name', isBn),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            Text(
                              isBn
                                  ? 'দ্রুত প্রাথমিক সেটআপ'
                                  : 'Quick Initial Setup',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryLight,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          isBn
                              ? 'ধাপ ${BengaliUtils.toBengaliDigits(_step == 0 ? '1' : '2')}/২'
                              : 'Step ${_step == 0 ? 1 : 2}/2',
                          style: const TextStyle(
                            color: AppTheme.primaryDark,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: _step == 0 ? 0.5 : 1.0,
                      minHeight: 6,
                      backgroundColor: AppTheme.border,
                      color: AppTheme.primary,
                    ),
                  ),
                ],
              ),
            ),

            // Body content
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 240),
                child: SingleChildScrollView(
                  key: ValueKey(_step),
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                  child: _step == 0
                      ? _buildStep1(appState, isBn)
                      : _step == 1
                          ? _buildStep2(isBn)
                          : _buildRecoveryStep(isBn),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep1(AppStateProvider appState, bool isBn) {
    final years = AppConstants.academicYears();

    return Form(
      key: _step1FormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isBn ? 'ভাষা নির্বাচন করুন' : 'Choose App Language',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _LanguageOption(
                          label: 'বাংলা',
                          subtitle: 'Bengali',
                          selected: isBn,
                          onTap: () => appState.setLanguage(true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _LanguageOption(
                          label: 'English',
                          subtitle: 'ইংরেজি',
                          selected: !isBn,
                          onTap: () => appState.setLanguage(false),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isBn ? 'বিদ্যালয়ের তথ্য' : 'School Information',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isBn
                        ? 'এগুলো রিপোর্ট কার্ড ও ট্যাবুলেশন শিটে দেখাবে।'
                        : 'Shown on report cards and tabulation sheets.',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _nameBnCtrl,
                    decoration: InputDecoration(
                      labelText: isBn
                          ? 'বিদ্যালয়ের নাম (বাংলা)'
                          : 'School Name (Bengali)',
                      prefixIcon: const Icon(Icons.apartment_rounded),
                    ),
                    validator: (v) {
                      if ((v == null || v.trim().isEmpty) &&
                          _nameEnCtrl.text.trim().isEmpty) {
                        return isBn
                            ? 'অন্তত একটি নাম লিখুন'
                            : 'Enter at least one school name';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _nameEnCtrl,
                    decoration: InputDecoration(
                      labelText: isBn
                          ? 'বিদ্যালয়ের নাম (ইংরেজি)'
                          : 'School Name (English)',
                      prefixIcon: const Icon(Icons.school_outlined),
                    ),
                    validator: (v) {
                      if ((v == null || v.trim().isEmpty) &&
                          _nameBnCtrl.text.trim().isEmpty) {
                        return isBn
                            ? 'অন্তত একটি নাম লিখুন'
                            : 'Enter at least one school name';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: years.contains(_selectedYear)
                        ? _selectedYear
                        : years.last,
                    decoration: InputDecoration(
                      labelText: AppStrings.t('year', isBn),
                      prefixIcon: const Icon(Icons.calendar_today_outlined),
                    ),
                    items: years
                        .map(
                          (y) => DropdownMenuItem<int>(
                            value: y,
                            child: Text(BengaliUtils.formatNumber(y, isBn)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedYear = v);
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),
          ElevatedButton.icon(
            onPressed: _goToStep2,
            icon: const Icon(Icons.arrow_forward_rounded),
            label: Text(isBn ? 'পরবর্তী ধাপ' : 'Continue'),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.offline_pin_outlined,
                size: 15,
                color: AppTheme.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                isBn
                    ? '১০০% অফলাইন • ইন্টারনেট ছাড়াই নিরাপদে কাজ করে'
                    : '100% Offline • Works securely without internet',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStep2(bool isBn) {
    return Form(
      key: _pinFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryLight,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.lock_outline_rounded,
                          color: AppTheme.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isBn
                                  ? '৪-সংখ্যার পিন লক (ঐচ্ছিক)'
                                  : '4-Digit PIN Lock (Optional)',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              isBn
                                  ? 'শিক্ষার্থীর নম্বর সুরক্ষিত রাখতে পিন সেট করুন।'
                                  : 'Protect student marks on shared devices.',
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
                  const SizedBox(height: 12),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: _enablePin,
                    activeTrackColor: AppTheme.primary,
                    title: Text(
                      isBn ? 'অ্যাপ পিন লক চালু করুন' : 'Enable PIN Lock',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    onChanged: (v) => setState(() => _enablePin = v),
                  ),
                  if (_enablePin) ...[
                    const Divider(height: 20),
                    TextFormField(
                      controller: _pinCtrl,
                      keyboardType: TextInputType.number,
                      obscureText: _obscurePin,
                      maxLength: 4,
                      decoration: InputDecoration(
                        labelText: isBn ? 'নতুন ৪-সংখ্যার পিন' : 'New 4-Digit PIN',
                        prefixIcon: const Icon(Icons.pin_outlined),
                        counterText: '',
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePin
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () =>
                              setState(() => _obscurePin = !_obscurePin),
                        ),
                      ),
                      validator: (v) {
                        if (!_enablePin) return null;
                        final clean = BengaliUtils.toEnglishDigits(v ?? '').trim();
                        if (!RegExp(r'^\d{4}$').hasMatch(clean)) {
                          return isBn
                              ? 'সঠিক ৪টি সংখ্যা লিখুন'
                              : 'Enter exactly 4 digits';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _confirmPinCtrl,
                      keyboardType: TextInputType.number,
                      obscureText: _obscurePin,
                      maxLength: 4,
                      decoration: InputDecoration(
                        labelText:
                            isBn ? 'পিন পুনরায় লিখুন' : 'Confirm 4-Digit PIN',
                        prefixIcon: const Icon(Icons.verified_user_outlined),
                        counterText: '',
                      ),
                      validator: (v) {
                        if (!_enablePin) return null;
                        final pin = BengaliUtils.toEnglishDigits(_pinCtrl.text).trim();
                        final confirm = BengaliUtils.toEnglishDigits(v ?? '').trim();
                        if (confirm != pin) {
                          return isBn ? 'পিন দুটি মেলেনি' : 'PINs do not match';
                        }
                        return null;
                      },
                    ),
                    if (_canUseBiometrics) ...[
                      const SizedBox(height: 8),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        value: _enableBiometrics,
                        activeTrackColor: AppTheme.primary,
                        secondary: const Icon(
                          Icons.fingerprint_rounded,
                          color: AppTheme.primary,
                        ),
                        title: Text(
                          isBn
                              ? 'ফিঙ্গারপ্রিন্ট / বায়োমেট্রিক আনলক'
                              : 'Enable Biometric Unlock',
                          style: const TextStyle(fontSize: 14),
                        ),
                        onChanged: (v) => setState(() => _enableBiometrics = v),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),
          if (_enablePin)
            ElevatedButton.icon(
              onPressed: _saving ? null : _setupPinAndShowRecovery,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.shield_rounded),
              label: Text(
                isBn
                    ? 'পিন সেট করে রিকভারি কোড দেখুন'
                    : 'Set PIN & Show Recovery Code',
              ),
            )
          else
            ElevatedButton.icon(
              onPressed: _saving ? null : _skipPinAndFinish,
              icon: const Icon(Icons.check_circle_outline_rounded),
              label: Text(isBn ? 'শুরু করুন' : 'Get Started'),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: _saving ? null : () => setState(() => _step = 0),
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: Text(isBn ? 'পিছনে' : 'Back'),
                ),
              ),
              if (_enablePin)
                Expanded(
                  child: TextButton(
                    onPressed: _saving ? null : _skipPinAndFinish,
                    child: Text(isBn ? 'আপাতত এড়িয়ে যান' : 'Skip for now'),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRecoveryStep(bool isBn) {
    final code = _generatedRecoveryCode ?? '';
    final formatted = code.length == 8
        ? '${code.substring(0, 4)}-${code.substring(4)}'
        : code;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppTheme.accentLight,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppTheme.accent.withValues(alpha: 0.45)),
          ),
          child: Column(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: AppTheme.accent,
                size: 42,
              ),
              const SizedBox(height: 10),
              Text(
                isBn ? 'জরুরি রিকভারি কোড' : 'Important Recovery Code',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isBn
                    ? 'পিন ভুলে গেলে এই ৮-অক্ষরের কোডটি দিয়ে অফলাইনে অ্যাপ আনলক করতে পারবেন। এটি খাতায় লিখে রাখুন বা নিরাপদ স্থানে সংরক্ষণ করুন।'
                    : 'Write down this 8-character code in a safe place. It is the only way to recover your app offline if you forget your PIN.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.accent, width: 1.5),
                ),
                child: SelectableText(
                  formatted,
                  style: const TextStyle(
                    fontSize: 26,
                    letterSpacing: 3,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primaryDark,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: code));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        isBn
                            ? 'রিকভারি কোড কপি করা হয়েছে'
                            : 'Recovery code copied to clipboard',
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: Text(isBn ? 'কোড কপি করুন' : 'Copy Code'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        CheckboxListTile(
          value: _recoveryConfirmed,
          activeColor: AppTheme.primary,
          controlAffinity: ListTileControlAffinity.leading,
          onChanged: (v) => setState(() => _recoveryConfirmed = v ?? false),
          title: Text(
            isBn
                ? 'আমি রিকভারি কোডটি নিরাপদে লিখে রেখেছি।'
                : 'I have written down my recovery code safely.',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: (_recoveryConfirmed && !_saving)
              ? _finishAfterRecovery
              : null,
          icon: const Icon(Icons.check_rounded),
          label: Text(isBn ? 'সেটআপ সম্পন্ন করুন' : 'Finish Setup'),
        ),
      ],
    );
  }
}

class _LanguageOption extends StatelessWidget {
  const _LanguageOption({
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryLight : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppTheme.primary : AppTheme.border,
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: selected ? AppTheme.primary : AppTheme.textSecondary,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? AppTheme.primaryDark
                          : AppTheme.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
