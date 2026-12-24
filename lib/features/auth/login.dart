import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_assets.dart';
import '../../core/theme.dart';
import '../../core/services/api_service.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/atmospheric_background.dart';
import '../../core/widgets/circle_action_button.dart';
import 'otp.dart';

class Login extends StatefulWidget {
  const Login({super.key});

  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final TextEditingController _phoneController = TextEditingController();
  late final TapGestureRecognizer _termsRecognizer;
  late final TapGestureRecognizer _privacyRecognizer;
  bool _isLoading = false;
  String? _phoneError;

  static const String _termsUrl = 'https://pharmacustomer.com/terms';
  static const String _privacyUrl = 'https://pharmacustomer.com/privacy';

  @override
  void initState() {
    super.initState();
    _termsRecognizer = TapGestureRecognizer()
      ..onTap = () => _openLegalLink(_termsUrl, 'Terms & Conditions');
    _privacyRecognizer = TapGestureRecognizer()
      ..onTap = () => _openLegalLink(_privacyUrl, 'Privacy Policy');
  }

  Future<void> _openLegalLink(String rawUrl, String label) async {
    try {
      final launched = await launchUrl(
        Uri.parse(rawUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        AppToast.info(context, '$label will be available at $rawUrl');
      }
    } catch (_) {
      if (mounted) {
        AppToast.info(context, '$label will be available at $rawUrl');
      }
    }
  }

  @override
  void dispose() {
    _termsRecognizer.dispose();
    _privacyRecognizer.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final phone = _phoneController.text.trim();
    if (phone.length != 10) {
      setState(() => _phoneError = 'Please enter a valid 10-digit mobile number');
      return;
    }
    setState(() {
      _phoneError = null;
      _isLoading = true;
    });
    try {
      final res = await ApiService.sendOtp(phone);
      final cooldown = (res['cooldownSeconds'] as num?)?.toInt() ?? 60;
      final devOtp = ApiService.extractDevOtp(res);
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => Otp(
            phoneNumber: phone,
            initialCooldown: cooldown,
            devOtp: devOtp,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, e.toString().replaceAll('ValidationFailure: ', '').replaceAll('NetworkFailure: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hPad = AppTheme.horizontalPadding(context);
    final compact = AppTheme.isCompactWidth(context);
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Stack(
        children: [
          const Positioned.fill(child: SplashWaveBackdrop()),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 24),
                child: AppTheme.constrainWidth(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 8),
                      Center(
                        child: Container(
                          width: compact ? 84 : 96,
                          height: compact ? 84 : 96,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: AppTheme.softCardShadow,
                          ),
                          padding: const EdgeInsets.all(14),
                          child: Image.asset(
                            AppAssets.shieldPlusPills,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => const Icon(
                              Icons.health_and_safety_rounded,
                              color: AppTheme.primary,
                              size: 46,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Center(child: TwoToneBrandTitle(fontSize: 22)),
                      const SizedBox(height: 18),
                      Text(
                        'Welcome back',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: compact ? 24 : 28,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.text,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Enter your mobile number to get started',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppTheme.mutedText, fontSize: 14.5),
                      ),
                      const SizedBox(height: 24),
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: AppTheme.outlineBorder.withValues(alpha: 0.8),
                          ),
                          boxShadow: AppTheme.softCardShadow,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Mobile Number',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                                color: AppTheme.text,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  height: 52,
                                  padding: const EdgeInsets.symmetric(horizontal: 13),
                                  decoration: BoxDecoration(
                                    color: AppTheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: AppTheme.primary.withValues(alpha: 0.2),
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: const Text(
                                    '🇮🇳 +91',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.primaryDark,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _phoneController,
                                    keyboardType: TextInputType.phone,
                                    maxLength: 10,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                      LengthLimitingTextInputFormatter(10),
                                    ],
                                    onChanged: (val) {
                                      if (_phoneError != null && val.trim().length == 10) {
                                        setState(() => _phoneError = null);
                                      }
                                    },
                                    decoration: pharmaInputDecoration(
                                      label: '10-digit mobile number',
                                      hint: 'Enter mobile number',
                                      suffixIcon: const Icon(
                                        Icons.phone_outlined,
                                        color: AppTheme.primary,
                                      ),
                                    ).copyWith(
                                      errorText: _phoneError,
                                      counterText: '',
                                    ),
                                    onSubmitted: (_) => _submit(),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            const Row(
                              children: [
                                Icon(Icons.verified_user_outlined, size: 14, color: AppTheme.primary),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    "We'll send a 6-digit verification code via SMS",
                                    style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _phoneController,
                        builder: (context, value, _) {
                          final isValid = value.text.trim().length == 10;
                          final enabled = isValid && !_isLoading;
                          return SizedBox(
                            height: 54,
                            child: ElevatedButton(
                              onPressed: enabled ? _submit : null,
                              style: ElevatedButton.styleFrom(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(27),
                                ),
                                disabledBackgroundColor: _isLoading
                                    ? AppTheme.primary
                                    : const Color(0xFFD8EBEE),
                                disabledForegroundColor: _isLoading
                                    ? Colors.white
                                    : AppTheme.primaryDark.withValues(alpha: 0.55),
                              ),
                              child: _isLoading
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text('Get OTP'),
                                        SizedBox(width: 8),
                                        Icon(Icons.arrow_forward_rounded, size: 18),
                                      ],
                                    ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 24),
                      Center(
                        child: Text.rich(
                          TextSpan(
                            style: const TextStyle(fontSize: 12, color: AppTheme.mutedText),
                            children: [
                              const TextSpan(text: 'By continuing, you agree to our '),
                              TextSpan(
                                text: 'Terms & Conditions',
                                recognizer: _termsRecognizer,
                                style: const TextStyle(
                                  color: AppTheme.primaryDark,
                                  fontWeight: FontWeight.w600,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                              const TextSpan(text: ' and '),
                              TextSpan(
                                text: 'Privacy Policy',
                                recognizer: _privacyRecognizer,
                                style: const TextStyle(
                                  color: AppTheme.primaryDark,
                                  fontWeight: FontWeight.w600,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                              const TextSpan(text: '.'),
                            ],
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
