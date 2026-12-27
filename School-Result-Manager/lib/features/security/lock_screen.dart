import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/security_service.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_state_provider.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({
    super.key,
    required this.onUnlocked,
  });

  final VoidCallback onUnlocked;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen>
    with SingleTickerProviderStateMixin {
  String _pin = '';
  bool _verifying = false;
  bool _biometricAvailable = false;
  String? _errorText;

  late final AnimationController _shakeController;
  late final Animation<double> _shakeAnim;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _shakeAnim = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0, end: -12), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -12, end: 12), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 12, end: -8), weight: 2),
      TweenSequenceItem(tween: Tween(begin: -8, end: 8), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 8, end: 0), weight: 1),
    ]).animate(_shakeController);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initBiometrics();
    });
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  Future<void> _initBiometrics() async {
    final enabled = await SecurityService.instance.isBiometricEnabled();
    final supported = await SecurityService.instance.canUseBiometrics();
    if (!mounted) return;
    final available = enabled && supported;
    setState(() => _biometricAvailable = available);
    if (available) {
      await _promptBiometric();
    }
  }

  Future<void> _promptBiometric() async {
    final isBn = context.read<AppStateProvider>().isBn;
    final ok = await SecurityService.instance.authenticateWithBiometrics(
      reason: isBn
          ? 'অ্যাপ আনলক করতে বায়োমেট্রিক যাচাই করুন'
          : 'Authenticate to unlock School Result Manager',
    );
    if (ok && mounted) {
      widget.onUnlocked();
    }
  }

  void _onDigitTap(String digit) {
    if (_verifying || _pin.length >= 4) return;
    HapticFeedback.lightImpact();
    setState(() {
      _errorText = null;
      _pin += digit;
    });
    if (_pin.length == 4) {
      _verifyEnteredPin();
    }
  }

  void _onBackspace() {
    if (_verifying || _pin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _errorText = null;
      _pin = _pin.substring(0, _pin.length - 1);
    });
  }

  Future<void> _verifyEnteredPin() async {
    setState(() => _verifying = true);
    final ok = await SecurityService.instance.verifyPin(_pin);
    if (!mounted) return;

    if (ok) {
      HapticFeedback.mediumImpact();
      widget.onUnlocked();
      return;
    }

    HapticFeedback.heavyImpact();
    final isBn = context.read<AppStateProvider>().isBn;
    setState(() {
      _verifying = false;
      _pin = '';
      _errorText = isBn ? 'ভুল পিন, আবার চেষ্টা করুন' : 'Incorrect PIN. Please try again.';
    });
    _shakeController.forward(from: 0);
  }

  Future<void> _showRecoveryDialog() async {
    final isBn = context.read<AppStateProvider>().isBn;
    final codeCtrl = TextEditingController();
    final newPinCtrl = TextEditingController();
    final confirmPinCtrl = TextEditingController();

    bool verified = false;
    bool settingNewPin = false;
    String? dialogError;
    String? freshRecoveryCode;
    bool busy = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> checkCode() async {
            setDialogState(() {
              busy = true;
              dialogError = null;
            });
            final ok = await SecurityService.instance.verifyRecoveryCode(
              codeCtrl.text,
            );
            if (!ctx.mounted) return;
            if (ok) {
              setDialogState(() {
                verified = true;
                busy = false;
              });
            } else {
              setDialogState(() {
                busy = false;
                dialogError = isBn
                    ? 'রিকভারি কোডটি সঠিক নয়'
                    : 'Invalid recovery code';
              });
            }
          }

          Future<void> disableAndUnlock() async {
            setDialogState(() => busy = true);
            await SecurityService.instance.disablePinLock();
            if (!mounted) return;
            await context.read<AppStateProvider>().refreshSecurityFlags();
            if (ctx.mounted) Navigator.of(ctx).pop();
            if (mounted) widget.onUnlocked();
          }

          Future<void> saveNewPin() async {
            final p1 = BengaliUtils.toEnglishDigits(newPinCtrl.text).trim();
            final p2 = BengaliUtils.toEnglishDigits(confirmPinCtrl.text).trim();
            if (!RegExp(r'^\d{4}$').hasMatch(p1)) {
              setDialogState(() {
                dialogError = isBn
                    ? 'সঠিক ৪টি সংখ্যা লিখুন'
                    : 'Enter exactly 4 digits';
              });
              return;
            }
            if (p1 != p2) {
              setDialogState(() {
                dialogError =
                    isBn ? 'পিন দুটি মেলেনি' : 'PINs do not match';
              });
              return;
            }
            setDialogState(() {
              busy = true;
              dialogError = null;
            });
            final newCode =
                await SecurityService.instance.setPinAndGenerateRecovery(p1);
            if (!mounted) return;
            await context.read<AppStateProvider>().refreshSecurityFlags();
            if (!ctx.mounted) return;
            setDialogState(() {
              busy = false;
              freshRecoveryCode = newCode;
            });
          }

          if (freshRecoveryCode != null) {
            final formatted = freshRecoveryCode!.length == 8
                ? '${freshRecoveryCode!.substring(0, 4)}-${freshRecoveryCode!.substring(4)}'
                : freshRecoveryCode!;
            return AlertDialog(
              title: Text(
                isBn ? 'নতুন রিকভারি কোড' : 'New Recovery Code',
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isBn
                        ? 'আপনার নতুন পিন সেট হয়েছে। নতুন রিকভারি কোডটি নিরাপদে লিখে রাখুন:'
                        : 'Your new PIN is set. Save your new recovery code safely:',
                    style: const TextStyle(fontSize: 13.5),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.accentLight,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.accent),
                    ),
                    child: SelectableText(
                      formatted,
                      style: const TextStyle(
                        fontSize: 22,
                        letterSpacing: 2.5,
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
                    Clipboard.setData(ClipboardData(text: freshRecoveryCode!));
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: Text(isBn ? 'কপি' : 'Copy'),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    widget.onUnlocked();
                  },
                  child: Text(isBn ? 'আনলক করুন' : 'Unlock App'),
                ),
              ],
            );
          }

          return AlertDialog(
            title: Text(
              verified
                  ? (isBn ? 'পিন রিসেট করুন' : 'Reset PIN Lock')
                  : (isBn ? 'রিকভারি কোড দিয়ে আনলক' : 'Use Recovery Code'),
            ),
            content: SingleChildScrollView(
              child: !verified
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isBn
                              ? 'পিন সেট করার সময় দেওয়া ৮-অক্ষরের রিকভারি কোডটি লিখুন।'
                              : 'Enter the 8-character recovery code saved when you enabled PIN lock.',
                          style: const TextStyle(fontSize: 13.5),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: codeCtrl,
                          textCapitalization: TextCapitalization.characters,
                          autofocus: true,
                          decoration: InputDecoration(
                            labelText: isBn ? 'রিকভারি কোড' : 'Recovery Code',
                            hintText: 'XXXX-XXXX',
                            errorText: dialogError,
                          ),
                        ),
                      ],
                    )
                  : settingNewPin
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextField(
                              controller: newPinCtrl,
                              keyboardType: TextInputType.number,
                              obscureText: true,
                              maxLength: 4,
                              decoration: InputDecoration(
                                labelText: isBn
                                    ? 'নতুন ৪-সংখ্যার পিন'
                                    : 'New 4-Digit PIN',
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
                                labelText: isBn
                                    ? 'পিন নিশ্চিত করুন'
                                    : 'Confirm New PIN',
                                counterText: '',
                                errorText: dialogError,
                              ),
                            ),
                          ],
                        )
                      : Text(
                          isBn
                              ? 'কোড যাচাই সম্পন্ন হয়েছে। আপনি পিন লক বন্ধ করতে চান নাকি নতুন পিন সেট করতে চান?'
                              : 'Recovery code verified! Would you like to disable the PIN lock or set a new 4-digit PIN?',
                          style: const TextStyle(fontSize: 13.5),
                        ),
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.of(ctx).pop(),
                child: Text(AppStrings.t('cancel', isBn)),
              ),
              if (!verified)
                ElevatedButton(
                  onPressed: busy ? null : checkCode,
                  child: Text(isBn ? 'যাচাই করুন' : 'Verify'),
                )
              else if (!settingNewPin) ...[
                OutlinedButton(
                  onPressed: busy ? null : disableAndUnlock,
                  child: Text(isBn ? 'লক বন্ধ করুন' : 'Disable Lock'),
                ),
                ElevatedButton(
                  onPressed: busy
                      ? null
                      : () => setDialogState(() => settingNewPin = true),
                  child: Text(isBn ? 'নতুন পিন সেট' : 'Set New PIN'),
                ),
              ] else
                ElevatedButton(
                  onPressed: busy ? null : saveNewPin,
                  child: Text(AppStrings.t('save', isBn)),
                ),
            ],
          );
        },
      ),
    );

    codeCtrl.dispose();
    newPinCtrl.dispose();
    confirmPinCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateProvider>();
    final isBn = appState.isBn;
    final profile = appState.schoolProfile;
    final logoFile = profile.logoPath != null ? File(profile.logoPath!) : null;
    final hasLogo = logoFile != null && logoFile.existsSync();

    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 20,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Logo / badge
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: hasLogo ? Colors.white : AppTheme.primary,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: AppTheme.border),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.primary.withValues(alpha: 0.14),
                              blurRadius: 18,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: hasLogo
                            ? Image.file(logoFile, fit: BoxFit.cover)
                            : const Icon(
                                Icons.lock_rounded,
                                color: Colors.white,
                                size: 32,
                              ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        profile.displayName(isBn),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        AppStrings.t('enter_pin', isBn),
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 22),

                      // Animated PIN dots
                      AnimatedBuilder(
                        animation: _shakeAnim,
                        builder: (context, child) => Transform.translate(
                          offset: Offset(_shakeAnim.value, 0),
                          child: child,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(4, (i) {
                            final filled = i < _pin.length;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              margin: const EdgeInsets.symmetric(horizontal: 10),
                              width: filled ? 20 : 16,
                              height: filled ? 20 : 16,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _errorText != null
                                    ? AppTheme.danger.withValues(alpha: 0.85)
                                    : filled
                                        ? AppTheme.primary
                                        : Colors.transparent,
                                border: Border.all(
                                  color: _errorText != null
                                      ? AppTheme.danger
                                      : filled
                                          ? AppTheme.primary
                                          : AppTheme.textSecondary
                                              .withValues(alpha: 0.45),
                                  width: 2,
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 22,
                        child: _errorText != null
                            ? Text(
                                _errorText!,
                                style: const TextStyle(
                                  color: AppTheme.danger,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              )
                            : _verifying
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : null,
                      ),
                      const SizedBox(height: 18),

                      // Custom responsive numeric keypad
                      _buildKeypadRow(['1', '2', '3'], isBn),
                      const SizedBox(height: 12),
                      _buildKeypadRow(['4', '5', '6'], isBn),
                      const SizedBox(height: 12),
                      _buildKeypadRow(['7', '8', '9'], isBn),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          SizedBox(
                            width: 74,
                            height: 68,
                            child: _biometricAvailable
                                ? IconButton(
                                    onPressed: _promptBiometric,
                                    style: IconButton.styleFrom(
                                      backgroundColor: AppTheme.primaryLight,
                                      shape: const CircleBorder(),
                                    ),
                                    tooltip: isBn
                                        ? 'ফিঙ্গারপ্রিন্ট'
                                        : 'Biometric Unlock',
                                    icon: const Icon(
                                      Icons.fingerprint_rounded,
                                      size: 32,
                                      color: AppTheme.primaryDark,
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                          _KeyButton(
                            label: isBn ? '০' : '0',
                            onTap: () => _onDigitTap('0'),
                          ),
                          SizedBox(
                            width: 74,
                            height: 68,
                            child: IconButton(
                              onPressed: _onBackspace,
                              style: IconButton.styleFrom(
                                shape: const CircleBorder(),
                              ),
                              tooltip: isBn ? 'মুছুন' : 'Backspace',
                              icon: const Icon(
                                Icons.backspace_outlined,
                                size: 24,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),

                      // Recovery code flow
                      TextButton.icon(
                        onPressed: _showRecoveryDialog,
                        icon: const Icon(Icons.key_rounded, size: 18),
                        label: Text(
                          isBn
                              ? 'পিন ভুলে গেছেন? রিকভারি কোড ব্যবহার করুন'
                              : 'Forgot PIN? Use Recovery Code',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildKeypadRow(List<String> digits, bool isBn) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: digits
          .map(
            (d) => _KeyButton(
              label: isBn ? BengaliUtils.toBengaliDigits(d) : d,
              onTap: () => _onDigitTap(d),
            ),
          )
          .toList(),
    );
  }
}

class _KeyButton extends StatelessWidget {
  const _KeyButton({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(
        side: BorderSide(color: AppTheme.border, width: 1),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 74,
          height: 68,
          child: Center(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
