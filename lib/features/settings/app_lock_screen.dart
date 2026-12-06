// lib/features/settings/app_lock_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:account_app/core/widgets/urdu_aware_text.dart';
import 'package:account_app/core/widgets/app_toast.dart';
import 'package:account_app/core/services/language_service.dart';
import 'package:account_app/core/services/security_service.dart';
import 'package:account_app/core/theme/app_theme.dart';

class AppLockScreen extends StatefulWidget {
  final bool isSettingUp;
  final bool isChangingPin;
  final bool isVerifyingOnly;
  final VoidCallback? onUnlock;

  const AppLockScreen({
    super.key,
    this.isSettingUp = false,
    this.isChangingPin = false,
    this.isVerifyingOnly = false,
    this.onUnlock,
  });

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  String _enteredPin = '';
  String? _newPinCache;
  bool _isVerifyingOldPin = false;
  bool _isError = false;
  bool _isBiometricAvailable = false;
  bool _isAuthenticatingBiometrics = false;
  bool _isRecoveringPin = false;
  String? _errorTextOverride;

  @override
  void initState() {
    super.initState();
    _isVerifyingOldPin = widget.isChangingPin;
    _loadInitialState();
  }

  Future<void> _loadInitialState() async {
    if (!widget.isSettingUp && !_isVerifyingOldPin && !widget.isVerifyingOnly) {
      await _checkBiometrics();
    }
  }

  Future<void> _checkBiometrics() async {
    final securityService =
        Provider.of<SecurityService>(context, listen: false);
    final isAvailable = await securityService.isBiometricsAvailable();
    final isEnabled = await securityService.isBiometricEnabled();

    if (mounted) {
      setState(() {
        _isBiometricAvailable = isAvailable && isEnabled;
      });

      if (_isBiometricAvailable) {
        await _authenticateWithBiometrics();
      }
    }
  }

  Future<void> _authenticateWithBiometrics() async {
    if (_isAuthenticatingBiometrics) return;
    setState(() => _isAuthenticatingBiometrics = true);
    final securityService =
        Provider.of<SecurityService>(context, listen: false);
    final isUrdu = Provider.of<LanguageService>(context, listen: false).isUrdu;
    try {
      final isAuthenticated = await securityService.authenticateWithBiometrics(
        localizedReason: isUrdu
            ? 'ایپ کھولنے کے لیے اپنی شناخت کی تصدیق کریں'
            : 'Authenticate to unlock Karobari Saathi',
      );

      if (isAuthenticated && mounted) {
        widget.onUnlock?.call();
      }
    } finally {
      if (mounted) setState(() => _isAuthenticatingBiometrics = false);
    }
  }

  void _onNumberTap(String digit) {
    if (_enteredPin.length < 4) {
      setState(() {
        _enteredPin += digit;
        _isError = false;
        _errorTextOverride = null;
      });

      if (_enteredPin.length == 4) {
        _validatePin(_enteredPin);
      }
    }
  }

  void _onBackspaceTap() {
    if (_enteredPin.isNotEmpty) {
      setState(() {
        _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
        _isError = false;
        _errorTextOverride = null;
      });
    }
  }

  Future<void> _showForgotPinDialog(
    BuildContext context,
    bool isUrdu,
    String? fontFamily,
  ) async {
    if (widget.isVerifyingOnly || _isRecoveringPin) return;
    final emailController = TextEditingController();
    final codeController = TextEditingController();
    var codeSent = false;
    var isBusy = false;
    String? maskedEmail;
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          backgroundColor: Colors.white,
          title: Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.slateColor.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                PhosphorIcons.envelopeSimple(),
                color: AppTheme.verifiedGold,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: UrduAwareText(
                isUrdu ? 'PIN بحال کریں' : 'Recover PIN',
                style: TextStyle(
                  fontFamily: fontFamily,
                  color: AppTheme.darkColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
          ]),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UrduAwareText(
                codeSent
                    ? (isUrdu
                        ? 'ہم نے $maskedEmail پر عارضی کوڈ بھیجا ہے۔ نیا PIN بنانے کے لیے کوڈ درج کریں۔'
                        : 'A temporary code was sent to $maskedEmail. Enter it to create a new PIN.')
                    : (isUrdu
                        ? 'آپ کے محفوظ ای میل پر عارضی کوڈ بھیجا جائے گا۔ اگر پروفائل میں ای میل موجود نہیں تو یہاں درج کریں۔'
                        : 'A temporary code will be sent to your saved email. If no email is on your profile, enter one here.'),
                style: TextStyle(
                  fontFamily: fontFamily,
                  fontSize: 13,
                  color: Colors.grey[700],
                ),
              ),
              const SizedBox(height: 16),
              if (!codeSent)
                TextField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: InputDecoration(
                    labelText: isUrdu
                        ? 'ای میل (اگر پروفائل میں نہیں)'
                        : 'Email (if not on profile)',
                    hintText: 'example@email.com',
                    filled: true,
                    fillColor: Colors.grey.shade50,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: AppTheme.verifiedGold,
                        width: 2,
                      ),
                    ),
                  ),
                )
              else
                TextField(
                  controller: codeController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  decoration: InputDecoration(
                    labelText: isUrdu ? '6 ہندسوں کا کوڈ' : '6-digit code',
                    counterText: '',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              if (errorText != null) ...[
                const SizedBox(height: 10),
                UrduAwareText(
                  errorText!,
                  style: const TextStyle(
                    color: AppTheme.redColor,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed:
                  isBusy ? null : () => Navigator.pop(dialogContext),
              child: UrduAwareText(
                isUrdu ? 'منسوخ' : 'Cancel',
                style: TextStyle(fontFamily: fontFamily),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.verifiedGold,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: isBusy
                  ? null
                  : () async {
                      setDialogState(() {
                        isBusy = true;
                        errorText = null;
                      });
                      try {
                        if (!codeSent) {
                          final result = await FirebaseFunctions.instance
                              .httpsCallable('requestPinRecoveryCode')
                              .call({
                            'email': emailController.text.trim(),
                          });
                          if (!dialogContext.mounted) return;
                          setDialogState(() {
                            maskedEmail = result.data['maskedEmail'] as String?;
                            codeSent = true;
                          });
                        } else {
                          await FirebaseFunctions.instance
                              .httpsCallable('verifyPinRecoveryCode')
                              .call({
                            'code': codeController.text.trim(),
                          });
                          if (!dialogContext.mounted || !mounted) return;
                          Navigator.pop(dialogContext);
                          setState(() {
                            _isRecoveringPin = true;
                            _newPinCache = null;
                            _enteredPin = '';
                            _isError = false;
                            _errorTextOverride = null;
                          });
                          AppToast.success(
                            context,
                            isUrdu
                                ? 'ای میل کی تصدیق ہو گئی، اب نیا PIN بنائیں۔'
                                : 'Email verified. Create your new PIN.',
                          );
                        }
                      } on FirebaseFunctionsException catch (error) {
                        if (!dialogContext.mounted) return;
                        setDialogState(() {
                          errorText = switch (error.code) {
                            'resource-exhausted' => isUrdu
                                ? 'زیادہ کوششیں ہو گئیں۔ کچھ دیر بعد دوبارہ کوشش کریں۔'
                                : 'Too many attempts. Please wait and try again.',
                            'failed-precondition' => isUrdu
                                ? 'ای میل ریکوری سروس ابھی سیٹ اپ نہیں ہے۔'
                                : 'Email recovery is not configured yet.',
                            'invalid-argument' => isUrdu
                                ? 'پروفائل میں درست ای میل درج کریں۔'
                                : 'Add a valid email address to your profile.',
                            'permission-denied' => isUrdu
                                ? 'کوڈ غلط یا زائدالمیعاد ہے۔'
                                : 'The code is incorrect or expired.',
                            'unavailable' => isUrdu
                                ? 'ای میل نہیں بھیجی جا سکی۔ کچھ دیر بعد دوبارہ کوشش کریں۔'
                                : 'The email could not be sent. Please try again later.',
                            _ => isUrdu
                                ? 'ریکوری مکمل نہیں ہو سکی۔ انٹرنیٹ چیک کرکے دوبارہ کوشش کریں۔'
                                : 'Recovery failed. Check your connection and try again.',
                          };
                        });
                      } catch (error, stackTrace) {
                        debugPrint(
                          'PIN recovery failed: $error\n$stackTrace',
                        );
                        if (!dialogContext.mounted) return;
                        setDialogState(() {
                          errorText = isUrdu
                              ? 'ریکوری مکمل نہیں ہو سکی۔ دوبارہ کوشش کریں۔'
                              : 'Recovery failed. Please try again.';
                        });
                      } finally {
                        if (dialogContext.mounted) {
                          setDialogState(() => isBusy = false);
                        }
                      }
                    },
              child: UrduAwareText(
                isBusy
                    ? (isUrdu ? 'انتظار کریں...' : 'Please wait...')
                    : codeSent
                        ? (isUrdu ? 'تصدیق کریں' : 'Verify code')
                        : (isUrdu ? 'کوڈ بھیجیں' : 'Send code'),
                style: TextStyle(fontFamily: fontFamily),
              ),
            ),
          ],
        ),
      ),
    );
    emailController.dispose();
    codeController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final languageService = Provider.of<LanguageService>(context);
    final isUrdu = languageService.isUrdu;
    final fontFamily = isUrdu ? 'NooriNastaleeq' : '';

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppTheme.slateColor, AppTheme.verifiedGold],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              if ((widget.isSettingUp ||
                      widget.isChangingPin ||
                      widget.isVerifyingOnly ||
                      Navigator.canPop(context)) &&
                  _newPinCache == null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: [
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_back_rounded,
                            color: Colors.white),
                      ),
                    ],
                  ),
                )
              else
                const SizedBox(height: 16),

              // Top Logo & Header (Default layout)
              Expanded(
                flex: 1,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.15),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.4),
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.25),
                            blurRadius: 20,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          'assets/images/icons/zalooq.png',
                          width: 80,
                          height: 80,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    UrduAwareText(
                      isUrdu ? 'کاروباری ساتھی' : 'Karobari Sathi',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        fontFamily: fontFamily,
                        shadows: [
                          Shadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            offset: const Offset(0, 2),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.25),
                        ),
                      ),
                      child: UrduAwareText(
                        isUrdu ? 'پرو ڈیجیٹل کھاتہ' : 'PRO LEDGER',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.95),
                          fontFamily: fontFamily,
                          letterSpacing: isUrdu ? 0 : 3.0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Edge-to-Edge Bottom Slate & Gold Card Container spanning screen width
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppTheme.slateColor, AppTheme.verifiedGold],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.zero,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      blurRadius: 24,
                      offset: const Offset(0, -6),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    UrduAwareText(
                      _getStatusText(isUrdu),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        fontFamily: fontFamily,
                      ),
                    ),
                    const SizedBox(height: 4),
                    UrduAwareText(
                      isUrdu
                          ? 'اپنا 4 ہندسوں کا پن کوڈ درج کریں'
                          : 'Enter your 4-digit security PIN',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.8),
                        fontFamily: fontFamily,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // PIN Dots Indicator (forced LTR for default style in both languages)
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(4, (index) {
                          final isFilled = index < _enteredPin.length;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            margin:
                                const EdgeInsets.symmetric(horizontal: 10),
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isFilled
                                  ? (_isError
                                      ? AppTheme.redColor
                                      : Colors.white)
                                  : Colors.white.withValues(alpha: 0.3),
                              border: Border.all(
                                color: isFilled
                                    ? (_isError
                                        ? AppTheme.redColor
                                        : Colors.white)
                                    : Colors.white.withValues(alpha: 0.5),
                                width: 1.5,
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Error text
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: _isError
                          ? UrduAwareText(
                              _getErrorText(isUrdu),
                              key: const ValueKey('pin-error'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppTheme.redColor,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                fontFamily: fontFamily,
                              ),
                            )
                          : const SizedBox(
                              key: ValueKey('pin-hint'),
                              height: 18,
                            ),
                    ),
                    const SizedBox(height: 12),

                    // Custom On-Screen Keypad inside Edge-to-Edge Card (forced LTR for default 3-column layout in both languages)
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildKeypadRow(['1', '2', '3']),
                          const SizedBox(height: 12),
                          _buildKeypadRow(['4', '5', '6']),
                          const SizedBox(height: 12),
                          _buildKeypadRow(['7', '8', '9']),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _isBiometricAvailable &&
                                      !widget.isSettingUp &&
                                      !_isVerifyingOldPin &&
                                      !widget.isVerifyingOnly
                                  ? _buildKeypadActionKey(
                                      icon: Icons.fingerprint_rounded,
                                      onTap: _authenticateWithBiometrics,
                                    )
                                  : const SizedBox(width: 64, height: 64),
                              _buildKeypadButton('0'),
                              _buildKeypadActionKey(
                                icon: Icons.backspace_rounded,
                                onTap: _onBackspaceTap,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Forgot PIN button
                    if (!widget.isSettingUp &&
                        !_isVerifyingOldPin &&
                        !widget.isVerifyingOnly &&
                        !_isRecoveringPin) ...[
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: () => _showForgotPinDialog(context, isUrdu, fontFamily),
                        child: UrduAwareText(
                          isUrdu ? 'پن بھول گئے؟ (ای میل کے ذریعے بحال کریں)' : 'Forgot PIN? (Recover via Email)',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            fontFamily: fontFamily,
                            decoration: TextDecoration.underline,
                            decorationColor: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKeypadRow(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: digits.map((digit) => _buildKeypadButton(digit)).toList(),
    );
  }

  Widget _buildKeypadButton(String digit) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _onNumberTap(digit),
        borderRadius: BorderRadius.circular(32),
        splashColor: Colors.white.withValues(alpha: 0.3),
        highlightColor: Colors.white.withValues(alpha: 0.15),
        child: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.15),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.3),
              width: 1,
            ),
          ),
          child: Center(
            child: Text(
              digit,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
                fontFamily: '',
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKeypadActionKey({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(32),
        splashColor: Colors.white.withValues(alpha: 0.3),
        highlightColor: Colors.white.withValues(alpha: 0.15),
        child: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.15),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.3),
              width: 1,
            ),
          ),
          child: Center(
            child: Icon(
              icon,
              color: Colors.white,
              size: 24,
            ),
          ),
        ),
      ),
    );
  }

  String _getStatusText(bool isUrdu) {
    if (_isVerifyingOldPin) {
      return isUrdu ? 'پرانا پن کوڈ درج کریں' : 'Enter old PIN code';
    }
    if (_isRecoveringPin ||
        widget.isSettingUp ||
        (widget.isChangingPin && !_isVerifyingOldPin)) {
      if (_newPinCache == null) {
        return isUrdu
            ? 'نیا 4 ہندسوں کا کوڈ درج کریں'
            : 'Enter new 4-digit PIN';
      } else {
        return isUrdu ? 'تصدیق کے لیے دوبارہ درج کریں' : 'Re-enter to confirm';
      }
    }
    if (widget.isVerifyingOnly) {
      return isUrdu ? 'تصدیق کے لیے پن کوڈ درج کریں' : 'Enter PIN to verify';
    }
    return isUrdu ? 'اپنا پن کوڈ درج کریں' : 'Enter your PIN code';
  }

  String _getErrorText(bool isUrdu) {
    if (_errorTextOverride != null) return _errorTextOverride!;
    if (_isVerifyingOldPin) {
      return isUrdu ? 'پرانا پن کوڈ درست نہیں ہے' : 'Old PIN is incorrect';
    }
    if (widget.isSettingUp || widget.isChangingPin || _isRecoveringPin) {
      return isUrdu ? 'پن کوڈ میچ نہیں ہوا' : 'PINs do not match';
    }
    return isUrdu ? 'غلط پن کوڈ' : 'Wrong PIN Code';
  }

  Future<void> _showPinFailure({
    required SecurityService securityService,
    required bool isUrdu,
    required String fallbackMessage,
  }) async {
    final retryDelay = await securityService.pinRetryDelay();
    final remainingSeconds = retryDelay.inSeconds +
        (retryDelay.inMilliseconds.remainder(1000) > 0 ? 1 : 0);
    if (!mounted) return;

    setState(() {
      _isError = true;
      _errorTextOverride = retryDelay > Duration.zero
          ? (isUrdu
              ? 'بہت زیادہ کوششیں ہو گئیں۔ $remainingSeconds سیکنڈ بعد دوبارہ کوشش کریں۔'
              : 'Too many attempts. Try again in $remainingSeconds seconds.')
          : fallbackMessage;
      _enteredPin = '';
    });
  }

  Future<void> _validatePin(String enteredPin) async {
    await Future.delayed(const Duration(milliseconds: 150));
    if (!mounted) return;

    final securityService =
        Provider.of<SecurityService>(context, listen: false);
    final isUrdu = Provider.of<LanguageService>(context, listen: false).isUrdu;
    final cleanPin = enteredPin.trim();

    try {
      if (_isVerifyingOldPin) {
        final isValid = await securityService.validatePin(cleanPin);
        if (isValid) {
          setState(() {
            _isVerifyingOldPin = false;
            _enteredPin = '';
            _isError = false;
            _errorTextOverride = null;
          });
        } else {
          await _showPinFailure(
            securityService: securityService,
            isUrdu: isUrdu,
            fallbackMessage:
                isUrdu ? 'پرانا پن کوڈ درست نہیں ہے' : 'Old PIN is incorrect',
          );
        }
        return;
      }

      if (widget.isSettingUp || widget.isChangingPin || _isRecoveringPin) {
        if (_newPinCache == null) {
          setState(() {
            _newPinCache = cleanPin;
            _enteredPin = '';
          });
        } else {
          if (cleanPin == _newPinCache) {
            await securityService.setNewPin(cleanPin);
            if (mounted) {
              if (_isRecoveringPin) {
                setState(() => _isRecoveringPin = false);
                widget.onUnlock?.call();
              } else {
                Navigator.pop(context, true);
              }
            }
          } else {
            setState(() {
              _isError = true;
              _errorTextOverride = null;
              _enteredPin = '';
              _newPinCache = null;
            });
          }
        }
      } else {
        final isValid = await securityService.validatePin(cleanPin);
        if (isValid) {
          if (widget.isVerifyingOnly) {
            if (mounted) {
              Navigator.pop(context, true);
            }
            return;
          }
          widget.onUnlock?.call();
        } else {
          await _showPinFailure(
            securityService: securityService,
            isUrdu: isUrdu,
            fallbackMessage: isUrdu ? 'غلط پن کوڈ' : 'Wrong PIN Code',
          );
        }
      }
    } catch (error, stackTrace) {
      debugPrint('PIN verification failed: $error\n$stackTrace');
      if (!mounted) return;
      setState(() {
        _isError = true;
        _errorTextOverride = isUrdu
            ? 'پن کی تصدیق نہیں ہو سکی۔ دوبارہ کوشش کریں۔'
            : 'Could not verify PIN. Please try again.';
        _enteredPin = '';
      });
    }
  }
}
