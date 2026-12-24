import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_assets.dart';
import '../../core/theme.dart';
import '../../core/errors/failures.dart';
import '../../core/services/api_service.dart';
import '../profile/providers/profile_notifier.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/atmospheric_background.dart';
import '../../core/widgets/circle_action_button.dart';
import 'models/auth_session.dart';
import 'providers/auth_provider.dart';
import '../home/main_nav_wrapper.dart';
import '../onboarding/profile_setup.dart';

class Otp extends StatefulWidget {
  final String? phoneNumber;
  final int initialCooldown;
  final String? devOtp;
  const Otp({
    super.key,
    this.phoneNumber,
    this.initialCooldown = 60,
    this.devOtp,
  });

  @override
  State<Otp> createState() => _OtpState();
}

class _OtpState extends State<Otp> {
  final TextEditingController _otpController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool hasError = false;
  String? _errorMessage;
  bool _isVerifying = false;
  int _secondsLeft = 60;
  String? _devOtp;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _devOtp = widget.devOtp;
    _startTimer(widget.initialCooldown);
  }

  @override
  void didUpdateWidget(covariant Otp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.devOtp != oldWidget.devOtp &&
        widget.devOtp != null &&
        widget.devOtp!.isNotEmpty) {
      _devOtp = widget.devOtp;
    }
  }

  void _startTimer([int? seconds]) {
    _timer?.cancel();
    setState(() => _secondsLeft = seconds ?? widget.initialCooldown);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsLeft > 0) {
        setState(() => _secondsLeft--);
      } else {
        timer.cancel();
      }
    });
  }

  Future<void> _resendOtp() async {
    if (_secondsLeft == 0) {
      final phone = widget.phoneNumber ?? '';
      if (phone.isNotEmpty) {
        try {
          final res = await ApiService.sendOtp(phone);
          final cooldown = (res['cooldownSeconds'] as num?)?.toInt() ?? 60;
          final nextOtp = ApiService.extractDevOtp(res);
          if (!mounted) return;
          setState(() => _devOtp = nextOtp);
          _startTimer(cooldown);
          AppToast.success(context, 'New OTP sent to your number');
        } catch (e) {
          if (!mounted) return;
          AppToast.error(context, _formatError(e));
        }
      }
    }
  }

  String _formatError(Object e) => e is Failure ? e.message : e.toString();

  Future<void> _verifyOtp() async {
    if (_isVerifying) return;
    final code = _otpController.text.trim();
    if (code.length != 6) return;

    final phone = widget.phoneNumber ?? '';
    setState(() {
      _isVerifying = true;
      hasError = false;
      _errorMessage = null;
    });

    try {
      final res = await ApiService.verifyOtp(phone, code);
      if (!mounted) return;

      final isNewUser = res['isNewUser'] as bool?;
      final isRegisteredFlag = res['isRegistered'] as bool?;
      final token = res['token'] as String? ?? '';
      final cust = res['customer'] as Map<String, dynamic>?;
      final rawCustId = cust?['customerId'] as String? ?? cust?['_id'] as String? ?? cust?['id'] as String? ?? 'u_customer';
      final customerId = rawCustId;
      if (cust != null) {
        ApiService.setCachedCustomerProfile(cust);
      }
      if (customerId.isNotEmpty && customerId != 'u_customer') {
        ApiService.setCustomerId(customerId);
      }
      final name = cust?['fullName'] as String? ?? 'User';
      final hasCompletedName = cust != null &&
          (cust['fullName'] as String?)?.trim().isNotEmpty == true &&
          cust['fullName'] != 'User';

      final isRegistered = (isRegisteredFlag == true) ||
          (isNewUser == false) ||
          hasCompletedName;
      final isConfirmedNewUser = (isNewUser == true) || (isRegisteredFlag == false);

      // Existing users must receive a session token; verified new users receive
      // theirs after completing registration in ProfileSetup.
      if (token.isEmpty && (isRegistered || !isConfirmedNewUser)) {
        const msg = 'Sign-in could not be completed. Please request a new OTP.';
        setState(() {
          hasError = true;
          _errorMessage = msg;
        });
        AppToast.error(context, msg);
        return;
      }

      if (token.isNotEmpty) {
        final session = AuthSession(
          accessToken: token,
          refreshToken: token,
          accessExpiresAt: DateTime.now().toUtc().add(const Duration(days: 30)),
          userId: customerId,
        );
        await context.read<AuthProvider>().onOtpSuccess(session);
      }

      // Update ProfileNotifier with verified customer data
      if (mounted) {
        final profile = context.read<ProfileNotifier>();
        if (cust != null) {
          profile.setName(name);
          profile.setPhone(cust['mobileNumber'] as String? ?? phone);
          if (cust['email'] != null) profile.setEmail(cust['email'] as String);
          if (cust['addresses'] is List && (cust['addresses'] as List).isNotEmpty) {
            final addrs = cust['addresses'] as List;
            final defAddr = addrs.firstWhere(
              (a) => a is Map && a['isDefault'] == true,
              orElse: () => addrs.first,
            ) as Map<String, dynamic>?;
            if (defAddr != null) {
              final line1 = defAddr['addressLine1'] ?? '';
              final city = defAddr['city'] ?? '';
              final fullAddr = [line1, city].where((s) => s.toString().isNotEmpty).join(', ');
              if (fullAddr.isNotEmpty) profile.setAddress(fullAddr);
            }
          }
        } else {
          profile.setPhone(phone);
        }
        setState(() {
          hasError = false;
          _errorMessage = null;
        });

        if (isRegistered) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(
              builder: (context) => MainNavWrapper(
                name: name,
                phoneNumber: phone,
              ),
            ),
            (route) => false,
          );
        } else {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => ProfileSetup(phoneNumber: phone)),
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      final msg = _formatError(e);
      setState(() {
        hasError = true;
        _errorMessage = msg;
      });
      AppToast.error(context, msg);
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final raw = widget.phoneNumber ?? '';
    // Show only last 3 digits: +91 XXXXXXX543
    final masked = '+91 ${raw.substring(0, raw.length > 3 ? raw.length - 3 : 0).replaceAll(RegExp(r'\d'), 'X')}${raw.substring(raw.length > 3 ? raw.length - 3 : 0)}';
    final phoneDisplay = raw.isNotEmpty ? masked : '+91 ••••••••••';
    final timerText = '00:${_secondsLeft.toString().padLeft(2, '0')}';

    final hPad = AppTheme.horizontalPadding(context);
    final compact = AppTheme.isCompactWidth(context);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Stack(
        children: [
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AtmosphericHeaderBackdrop(height: 230),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 24),
              child: AppTheme.constrainWidth(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: CircleActionButton(
                        icon: Icons.arrow_back_ios_new_rounded,
                        tooltip: 'Back',
                        size: 40,
                        iconSize: 18,
                        onTap: () => Navigator.pop(context),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: compact ? 76 : 88,
                      height: compact ? 76 : 88,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: AppTheme.softCardShadow,
                      ),
                      padding: const EdgeInsets.all(14),
                      child: Image.asset(
                        AppAssets.rxShieldDoc,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.mark_email_read_outlined,
                          color: AppTheme.primary,
                          size: 38,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Verify Mobile Number',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: compact ? 22 : 25,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.text,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text('Code sent to ', style: TextStyle(color: AppTheme.mutedText)),
                        Text(
                          phoneDisplay,
                          style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.text),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Change mobile number',
                          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.edit_outlined, size: 17, color: AppTheme.primary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
              if (_devOtp != null && _devOtp!.isNotEmpty) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _isVerifying
                      ? null
                      : () {
                          final code = _devOtp!;
                          setState(() {
                            hasError = false;
                            _errorMessage = null;
                            _otpController.value = TextEditingValue(
                              text: code,
                              selection: TextSelection.collapsed(offset: code.length),
                            );
                          });
                          if (code.length == 6) _verifyOtp();
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.primary.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.key_rounded, size: 16, color: AppTheme.primary),
                        const SizedBox(width: 8),
                        Text(
                          'OTP: $_devOtp',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.5,
                            color: AppTheme.primaryDark,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppTheme.primary,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'Tap to fill',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ] else
                const SizedBox(height: 12),
              Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)],
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: List.generate(6, (index) {
                            final text = _otpController.text;
                            final char = index < text.length ? text[index] : (index == text.length ? '|' : '•');
                            return Container(
                              width: 42,
                              height: 50,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: hasError
                                      ? AppTheme.error
                                      : (index <= text.length ? AppTheme.primary : Colors.grey.shade300),
                                ),
                                borderRadius: BorderRadius.circular(8),
                                color: hasError ? AppTheme.error.withValues(alpha: 0.05) : Colors.white,
                              ),
                              child: Text(
                                char,
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: hasError ? AppTheme.error : AppTheme.text,
                                ),
                              ),
                            );
                          }),
                        ),
                        if (hasError) ...[
                          const SizedBox(height: 16),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppTheme.error.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _errorMessage ?? 'Invalid OTP. The code entered does not match.',
                              style: const TextStyle(color: AppTheme.error, fontSize: 12),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ] else ...[
                          const SizedBox(height: 20),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.teal.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.sms_outlined, size: 14, color: AppTheme.primary),
                                const SizedBox(width: 8),
                                const Text(
                                  'Enter the 6-digit code sent via SMS',
                                  style: TextStyle(fontSize: 12, color: AppTheme.primary),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  // Invisible input layer for native numeric keyboard
                  Positioned.fill(
                    child: Opacity(
                      opacity: 0.0,
                      child: TextField(
                        controller: _otpController,
                        focusNode: _focusNode,
                        readOnly: _isVerifying,
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        maxLength: 6,
                        autofocus: true,
                        onChanged: (val) {
                          setState(() {
                            hasError = false;
                            _errorMessage = null;
                          });
                          if (val.length == 6) _verifyOtp();
                        },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (hasError) ...[
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          hasError = false;
                          _errorMessage = null;
                          _otpController.clear();
                        });
                        _focusNode.requestFocus();
                      },
                      child: const Row(
                        children: [
                          Icon(Icons.refresh, size: 16, color: AppTheme.error),
                          SizedBox(width: 4),
                          Text('Clear & Try Again', style: TextStyle(color: AppTheme.error, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                    const Spacer(),
                  ],
                  const Icon(Icons.access_time, size: 16, color: Colors.grey),
                  const SizedBox(width: 4),
                  const Text('Resend in ', style: TextStyle(color: Colors.grey)),
                  Text(timerText, style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primary)),
                ],
              ),
              const SizedBox(height: 12),
              if (hasError)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton(
                      onPressed: _secondsLeft == 0 ? _resendOtp : null,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        foregroundColor: AppTheme.primary,
                      ),
                      child: const Text(
                        'Resend via SMS',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                )
              else
                TextButton(
                  onPressed: _secondsLeft == 0 ? _resendOtp : null,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: AppTheme.primary,
                  ),
                  child: const Text(
                    'Resend OTP',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: _isVerifying ? null : _verifyOtp,
                  style: ElevatedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(27),
                    ),
                  ),
                  child: _isVerifying
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text('Verify & Continue'),
                            SizedBox(width: 8),
                            Icon(Icons.arrow_forward_rounded, size: 18),
                          ],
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
    );
  }
}
