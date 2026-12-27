import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/security_service.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_state_provider.dart';

class SecuritySettingsScreen extends StatefulWidget {
  const SecuritySettingsScreen({super.key});

  @override
  State<SecuritySettingsScreen> createState() => _SecuritySettingsScreenState();
}

class _SecuritySettingsScreenState extends State<SecuritySettingsScreen> {
  bool _canUseBiometrics = false;
  bool _checkingHardware = true;

  @override
  void initState() {
    super.initState();
    _checkBiometrics();
  }

  Future<void> _checkBiometrics() async {
    final supported = await SecurityService.instance.canUseBiometrics();
    if (mounted) {
      setState(() {
        _canUseBiometrics = supported;
        _checkingHardware = false;
      });
    }
  }

  Future<void> _showSetOrChangePinDialog({required bool isChanging}) async {
    final isBn = context.read<AppStateProvider>().isBn;
    final currentPinCtrl = TextEditingController();
    final newPinCtrl = TextEditingController();
    final confirmPinCtrl = TextEditingController();
    String? error;
    bool busy = false;

    final generatedCode = await showDialog<String?>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> submit() async {
            if (isChanging) {
              final cur =
                  BengaliUtils.toEnglishDigits(currentPinCtrl.text).trim();
              final ok = await SecurityService.instance.verifyPin(cur);
              if (!ok) {
                setDialogState(() {
                  error = isBn
                      ? 'বর্তমান পিন সঠিক নয়'
                      : 'Current PIN is incorrect';
                });
                return;
              }
            }

            final p1 = BengaliUtils.toEnglishDigits(newPinCtrl.text).trim();
            final p2 = BengaliUtils.toEnglishDigits(confirmPinCtrl.text).trim();
            if (!RegExp(r'^\d{4}$').hasMatch(p1)) {
              setDialogState(() {
                error = isBn
                    ? 'সঠিক ৪টি সংখ্যা লিখুন'
                    : 'Enter exactly 4 digits';
              });
              return;
            }
            if (p1 != p2) {
              setDialogState(() {
                error = isBn ? 'পিন দুটি মেলেনি' : 'PINs do not match';
              });
              return;
            }

            setDialogState(() {
              busy = true;
              error = null;
            });
            final code =
                await SecurityService.instance.setPinAndGenerateRecovery(p1);
            if (ctx.mounted) {
              Navigator.of(ctx).pop(code);
            }
          }

          return AlertDialog(
            title: Text(
              isChanging
                  ? (isBn ? 'পিন পরিবর্তন করুন' : 'Change 4-Digit PIN')
                  : (isBn ? 'পিন লক চালু করুন' : 'Enable 4-Digit PIN'),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isChanging) ...[
                    TextField(
                      controller: currentPinCtrl,
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      maxLength: 4,
                      decoration: InputDecoration(
                        labelText: isBn ? 'বর্তমান পিন' : 'Current PIN',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  TextField(
                    controller: newPinCtrl,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 4,
                    autofocus: !isChanging,
                    decoration: InputDecoration(
                      labelText: isBn ? 'নতুন ৪-সংখ্যার পিন' : 'New 4-Digit PIN',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: confirmPinCtrl,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 4,
                    decoration: InputDecoration(
                      labelText:
                          isBn ? 'নতুন পিন নিশ্চিত করুন' : 'Confirm New PIN',
                      counterText: '',
                      errorText: error,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.of(ctx).pop(null),
                child: Text(AppStrings.t('cancel', isBn)),
              ),
              ElevatedButton(
                onPressed: busy ? null : submit,
                child: Text(AppStrings.t('save', isBn)),
              ),
            ],
          );
        },
      ),
    );

    currentPinCtrl.dispose();
    newPinCtrl.dispose();
    confirmPinCtrl.dispose();

    if (generatedCode != null && mounted) {
      await context.read<AppStateProvider>().refreshSecurityFlags();
      if (mounted) {
        await _showRecoveryCodeDialog(generatedCode);
      }
    }
  }

  Future<void> _showRecoveryCodeDialog(String code) async {
    final isBn = context.read<AppStateProvider>().isBn;
    final formatted = code.length == 8
        ? '${code.substring(0, 4)}-${code.substring(4)}'
        : code;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: AppTheme.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isBn ? 'নতুন রিকভারি কোড' : 'New Recovery Code',
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isBn
                  ? 'পিন ভুলে গেলে অফলাইনে আনলক করার জন্য এই ৮-অক্ষরের কোডটি নিরাপদে লিখে রাখুন। পুরোনো কোড আর কাজ করবে না।'
                  : 'Save this 8-character code somewhere safe. It replaces any previous code and is needed if you forget your PIN.',
              style: const TextStyle(fontSize: 13.5, height: 1.4),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                color: AppTheme.accentLight,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.accent, width: 1.4),
              ),
              child: SelectableText(
                formatted,
                style: const TextStyle(
                  fontSize: 24,
                  letterSpacing: 3,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primaryDark,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: code));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    isBn
                        ? 'রিকভারি কোড কপি করা হয়েছে'
                        : 'Recovery code copied',
                  ),
                ),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: Text(isBn ? 'কপি' : 'Copy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(isBn ? 'আমি লিখে রেখেছি' : 'I Saved It'),
          ),
        ],
      ),
    );
  }

  Future<void> _showDisablePinDialog() async {
    final isBn = context.read<AppStateProvider>().isBn;
    final pinCtrl = TextEditingController();
    String? error;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> verifyAndDisable() async {
            final clean = BengaliUtils.toEnglishDigits(pinCtrl.text).trim();
            final ok = await SecurityService.instance.verifyPin(clean);
            if (!ok) {
              setDialogState(() {
                error = isBn ? 'ভুল পিন' : 'Incorrect PIN';
              });
              return;
            }
            await SecurityService.instance.disablePinLock();
            if (ctx.mounted) Navigator.of(ctx).pop(true);
          }

          return AlertDialog(
            title: Text(isBn ? 'পিন লক বন্ধ করুন' : 'Disable PIN Lock'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isBn
                      ? 'লক বন্ধ করতে আপনার বর্তমান ৪-সংখ্যার পিন লিখুন।'
                      : 'Enter your current 4-digit PIN to turn off app lock.',
                  style: const TextStyle(fontSize: 13.5),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pinCtrl,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  maxLength: 4,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: isBn ? 'বর্তমান পিন' : 'Current PIN',
                    counterText: '',
                    errorText: error,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(AppStrings.t('cancel', isBn)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
                onPressed: verifyAndDisable,
                child: Text(isBn ? 'লক বন্ধ করুন' : 'Disable'),
              ),
            ],
          );
        },
      ),
    );

    pinCtrl.dispose();
    if (confirmed == true && mounted) {
      await context.read<AppStateProvider>().refreshSecurityFlags();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isBn ? 'পিন লক বন্ধ করা হয়েছে' : 'PIN lock disabled',
            ),
          ),
        );
      }
    }
  }

  Future<void> _toggleBiometrics(bool enable) async {
    final appState = context.read<AppStateProvider>();
    await SecurityService.instance.setBiometricEnabled(enable);
    await appState.refreshSecurityFlags();
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateProvider>();
    final isBn = appState.isBn;
    final pinEnabled = appState.pinEnabled;
    final bioEnabled = appState.biometricEnabled;

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('security', isBn)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          // Status Hero Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: pinEnabled ? AppTheme.successBg : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: pinEnabled
                    ? AppTheme.success.withValues(alpha: 0.35)
                    : AppTheme.border,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: pinEnabled
                        ? AppTheme.success
                        : AppTheme.primaryLight,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    pinEnabled
                        ? Icons.verified_user_rounded
                        : Icons.shield_outlined,
                    color: pinEnabled ? Colors.white : AppTheme.primary,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pinEnabled
                            ? (isBn ? 'অ্যাপ লক সক্রিয় আছে' : 'App Lock Active')
                            : (isBn ? 'অ্যাপ লক বন্ধ আছে' : 'App Lock Off'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        pinEnabled
                            ? (isBn
                                ? 'প্রতিবার অ্যাপ খোলার সময় পিন চাওয়া হবে।'
                                : 'Your PIN is required to access student results.')
                            : (isBn
                                ? 'শেয়ার্ড ডিভাইসে তথ্য নিরাপদ রাখতে পিন সেট করুন।'
                                : 'Enable a 4-digit PIN to protect school records.'),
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
          ),

          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                if (!pinEnabled)
                  ListTile(
                    leading: const Icon(
                      Icons.pin_outlined,
                      color: AppTheme.primary,
                    ),
                    title: Text(
                      isBn ? '৪-সংখ্যার পিন লক চালু করুন' : 'Enable 4-Digit PIN',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      isBn
                          ? 'একটি ৮-অক্ষরের অফলাইন রিকভারি কোড তৈরি হবে'
                          : 'Generates an 8-character offline recovery code',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _showSetOrChangePinDialog(isChanging: false),
                  )
                else ...[
                  ListTile(
                    leading: const Icon(
                      Icons.password_rounded,
                      color: AppTheme.primary,
                    ),
                    title: Text(
                      isBn ? 'পিন পরিবর্তন করুন' : 'Change 4-Digit PIN',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      isBn
                          ? 'নতুন রিকভারি কোড তৈরি হবে'
                          : 'Generates a fresh recovery code',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _showSetOrChangePinDialog(isChanging: true),
                  ),
                  const Divider(height: 1, indent: 56, color: AppTheme.border),
                  ListTile(
                    leading: const Icon(
                      Icons.lock_open_rounded,
                      color: AppTheme.danger,
                    ),
                    title: Text(
                      isBn ? 'পিন লক বন্ধ করুন' : 'Disable PIN Lock',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.danger,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _showDisablePinDialog,
                  ),
                ],
                const Divider(height: 1, indent: 56, color: AppTheme.border),
                SwitchListTile.adaptive(
                  secondary: Icon(
                    Icons.fingerprint_rounded,
                    color: (pinEnabled && _canUseBiometrics)
                        ? AppTheme.primary
                        : AppTheme.textSecondary,
                  ),
                  value: pinEnabled && _canUseBiometrics && bioEnabled,
                  activeTrackColor: AppTheme.primary,
                  title: Text(
                    isBn ? 'বায়োমেট্রিক আনলক' : 'Biometric Unlock',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    _checkingHardware
                        ? (isBn ? 'যাচাই হচ্ছে...' : 'Checking device...')
                        : !_canUseBiometrics
                            ? (isBn
                                ? 'এই ডিভাইসে বায়োমেট্রিক পাওয়া যায়নি'
                                : 'Not available on this device')
                            : !pinEnabled
                                ? (isBn
                                    ? 'প্রথমে পিন লক চালু করুন'
                                    : 'Enable PIN lock first')
                                : (isBn
                                    ? 'ফিঙ্গারপ্রিন্ট দিয়ে দ্রুত আনলক করুন'
                                    : 'Use fingerprint to unlock faster'),
                  ),
                  onChanged: (pinEnabled && _canUseBiometrics)
                      ? _toggleBiometrics
                      : null,
                ),
              ],
            ),
          ),

          if (pinEnabled) ...[
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: () {
                appState.lockApp();
                Navigator.of(context).popUntil((route) => route.isFirst);
              },
              icon: const Icon(Icons.lock_rounded),
              label: Text(isBn ? 'এখনই অ্যাপ লক করুন' : 'Lock App Now'),
            ),
          ],

          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.enhanced_encryption_outlined,
                  color: AppTheme.primary,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isBn
                        ? 'আপনার সকল তথ্য SQLCipher দ্বারা এনক্রিপ্ট করে কেবল এই ডিভাইসেই সংরক্ষণ করা হয়। পিন ও রিকভারি কোড SHA-256 হ্যাশ আকারে নিরাপদ স্টোরেজে রাখা হয়।'
                        : 'All school records are encrypted locally with SQLCipher. Your PIN and recovery code are stored as salted SHA-256 hashes in Android secure storage.',
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: AppTheme.textSecondary,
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
