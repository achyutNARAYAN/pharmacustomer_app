import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme.dart';
import '../../core/services/api_service.dart';
import '../../core/widgets/app_toast.dart';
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
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppTheme.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.medical_services, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('PharmaCustomer', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.primary)),
                      Text('Your pharmacy care, online', style: TextStyle(fontSize: 12, color: Colors.grey)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 32),
              const Text('Welcome to PharmaCustomer', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: AppTheme.text)),
              const SizedBox(height: 8),
              const Text('Enter your mobile number to get started', style: TextStyle(color: Colors.grey, fontSize: 16)),
              const SizedBox(height: 32),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Mobile Number', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                          decoration: BoxDecoration(
                            color: Colors.teal.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.teal.withValues(alpha: 0.2)),
                          ),
                          child: const Row(
                            children: [
                              Text('🇮🇳 +91', style: TextStyle(fontWeight: FontWeight.bold)),

                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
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
                            decoration: InputDecoration(
                              hintText: 'Enter mobile number',
                              errorText: _phoneError,
                              suffixIcon: const Icon(Icons.phone, color: AppTheme.primary),
                              counterText: '',
                            ),
                            onSubmitted: (_) => _submit(),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      children: [
                        Icon(Icons.info_outline, size: 12, color: AppTheme.primary),
                        Text(
                          "We'll send a 6-digit verification code via SMS",
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 48),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _phoneController,
                builder: (context, value, _) {
                  final isValid = value.text.trim().length == 10;
                  final enabled = isValid && !_isLoading;
                  return SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: enabled ? _submit : null,
                      style: ElevatedButton.styleFrom(
                        disabledBackgroundColor: _isLoading
                            ? AppTheme.primary
                            : AppTheme.surfaceContainerDim,
                        disabledForegroundColor: _isLoading
                            ? Colors.white
                            : AppTheme.textSecondary,
                      ),
                      child: _isLoading
                          ? const Center(
                              child: SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                            )
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text('Get OTP'),
                                SizedBox(width: 8),
                                Icon(Icons.arrow_forward, size: 18),
                              ],
                            ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 32),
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
    );
  }
}
