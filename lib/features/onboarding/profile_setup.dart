import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/services/api_service.dart';
import '../profile/providers/profile_notifier.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/atmospheric_background.dart';
import '../../core/widgets/circle_action_button.dart';
import '../auth/login.dart';
import '../auth/models/auth_session.dart';
import '../auth/providers/auth_provider.dart';
import '../home/main_nav_wrapper.dart';

class ProfileSetup extends StatefulWidget {
  const ProfileSetup({super.key, this.phoneNumber = ''});
  final String phoneNumber;

  @override
  State<ProfileSetup> createState() => _ProfileSetupState();
}

class _ProfileSetupState extends State<ProfileSetup> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _dobController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  DateTime? _selectedDobDate;
  String? _selectedGender;
  bool _showGenderError = false;
  late String _phoneNumber;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _phoneNumber = widget.phoneNumber;
  }

  static const List<String> _genders = ['Female', 'Male', 'Other', 'Prefer not to say'];

  @override
  void dispose() {
    _nameController.dispose();
    _dobController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDobDate ?? DateTime(1995, 1, 1),
      firstDate: DateTime(1940),
      lastDate: DateTime.now(),
      initialDatePickerMode: DatePickerMode.year,
    );
    if (picked != null) {
      setState(() {
        _selectedDobDate = picked;
        _dobController.text =
            '${picked.day.toString().padLeft(2, '0')} / ${picked.month.toString().padLeft(2, '0')} / ${picked.year}';
      });
      _formKey.currentState?.validate();
    }
  }

  Future<void> _confirmLeaveSetup() async {
    final shouldLeave = await showPharmaConfirmSheet(
      context,
      title: 'Leave profile setup?',
      message: "You'll need to complete your profile before continuing. Return to login?",
      confirmLabel: 'Return to login',
      cancelLabel: 'Stay',
      icon: Icons.person_outline_rounded,
      destructive: true,
    );
    if (shouldLeave && mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute<void>(builder: (_) => const Login()),
        (_) => false,
      );
    }
  }

  Future<void> _completeProfile() async {
    final formValid = _formKey.currentState?.validate() ?? false;
    final genderMissing = _selectedGender == null;
    if (genderMissing != _showGenderError) {
      setState(() => _showGenderError = genderMissing);
    }
    if (!formValid || genderMissing) {
      return;
    }
    final name = _nameController.text.trim();
    final dobIso = _selectedDobDate != null
        ? '${_selectedDobDate!.year}-${_selectedDobDate!.month.toString().padLeft(2, '0')}-${_selectedDobDate!.day.toString().padLeft(2, '0')}'
        : '';
    final gender = switch (_selectedGender) {
      'Female' => 'FEMALE',
      'Male' => 'MALE',
      'Prefer not to say' => 'PREFER_NOT_TO_SAY',
      _ => 'OTHER',
    };

    setState(() => _isSaving = true);

    try {
      final res = await ApiService.registerCustomer(
        mobileNumber: _phoneNumber,
        fullName: name,
        email: _emailController.text.trim().isNotEmpty ? _emailController.text.trim() : null,
        dob: dobIso.isNotEmpty ? dobIso : null,
        gender: gender.isNotEmpty ? gender : null,
      );

      final token = (res['token'] as String?) ?? ApiService.token;
      final custMap = (res['customer'] is Map ? res['customer'] : res) as Map<String, dynamic>?;
      final rawCustId = custMap?['customerId'] as String? ?? custMap?['_id'] as String? ?? custMap?['id'] as String? ?? '';
      final customerId = rawCustId;
      if (custMap != null) {
        ApiService.setCachedCustomerProfile(custMap);
      }
      if (customerId.isNotEmpty && customerId != 'u_customer') {
        ApiService.setCustomerId(customerId);
      }

      if (token != null && token.isNotEmpty && mounted) {
        final session = AuthSession(
          accessToken: token,
          refreshToken: token,
          accessExpiresAt: DateTime.now().toUtc().add(const Duration(days: 30)),
          userId: customerId.isNotEmpty ? customerId : 'u_customer',
        );
        await context.read<AuthProvider>().onOtpSuccess(session);
      }

      if (mounted) {
        final profile = context.read<ProfileNotifier>();
        profile.setName(name);
        if (_phoneNumber.isNotEmpty) profile.setPhone(_phoneNumber);
        if (_emailController.text.trim().isNotEmpty) profile.setEmail(_emailController.text.trim());
      }

      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (_) => MainNavWrapper(
            name: name,
            phoneNumber: _phoneNumber,
            email: _emailController.text.trim(),
          ),
        ),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, e.toString().replaceAll('ValidationFailure: ', '').replaceAll('NetworkFailure: ', ''));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _confirmLeaveSetup();
      },
      child: Scaffold(
        backgroundColor: AppTheme.background,
        body: Column(
          children: [
            PharmaSubpageHeader(
              title: 'Complete Profile',
              subtitle: 'Personalize your medicine delivery & receipts',
              onBack: _confirmLeaveSetup,
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  AppTheme.horizontalPadding(context),
                  8,
                  AppTheme.horizontalPadding(context),
                  28,
                ),
                child: AppTheme.constrainWidth(
                  Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: AppTheme.outlineBorder.withValues(alpha: 0.75),
                            ),
                            boxShadow: AppTheme.softCardShadow,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildLabel('Full Name *', 'As per Gov ID'),
                              TextFormField(
                                controller: _nameController,
                                textCapitalization: TextCapitalization.words,
                                validator: (val) => (val == null || val.trim().isEmpty)
                                    ? 'Please enter your full name'
                                    : null,
                                decoration: pharmaInputDecoration(
                                  label: 'Full name',
                                  hint: 'Enter full name',
                                  prefixIcon: const Icon(Icons.badge_outlined),
                                ),
                              ),
                              const SizedBox(height: 16),
                              _buildLabel('Date of Birth *', ''),
                              TextFormField(
                                controller: _dobController,
                                readOnly: true,
                                onTap: _selectDate,
                                validator: (val) => (val == null || val.trim().isEmpty)
                                    ? 'Please select your date of birth'
                                    : null,
                                decoration: pharmaInputDecoration(
                                  label: 'Date of birth',
                                  hint: 'DD / MM / YYYY',
                                  prefixIcon: const Icon(Icons.calendar_today_outlined),
                                ),
                              ),
                              const SizedBox(height: 16),
                              _buildLabel('Email Address (Optional)', ''),
                              TextFormField(
                                controller: _emailController,
                                keyboardType: TextInputType.emailAddress,
                                validator: (val) {
                                  final trimmed = val?.trim() ?? '';
                                  if (trimmed.isEmpty) return null;
                                  if (!trimmed.contains('@') || !trimmed.contains('.')) {
                                    return 'Please enter a valid email address';
                                  }
                                  return null;
                                },
                                decoration: pharmaInputDecoration(
                                  label: 'Email address',
                                  hint: 'Enter email address',
                                  prefixIcon: const Icon(Icons.email_outlined),
                                ),
                              ),
                              const SizedBox(height: 16),
                              const Text(
                                'Gender *',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                  color: AppTheme.text,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: _genders.map((gender) {
                                  final isSelected = _selectedGender == gender;
                                  return ChoiceChip(
                                    label: Text(gender),
                                    selected: isSelected,
                                    onSelected: (_) => setState(() {
                                      _selectedGender = gender;
                                      _showGenderError = false;
                                    }),
                                    selectedColor: AppTheme.primary,
                                    backgroundColor: const Color(0xFFF8FAFC),
                                    labelStyle: TextStyle(
                                      color: isSelected ? Colors.white : AppTheme.text,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(20),
                                      side: BorderSide(
                                        color: isSelected
                                            ? AppTheme.primary
                                            : AppTheme.outlineBorder,
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                              if (_showGenderError) ...[
                                const SizedBox(height: 8),
                                const Text(
                                  'Please select a gender option',
                                  style: TextStyle(color: AppTheme.error, fontSize: 12),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          height: 54,
                          child: ElevatedButton(
                            onPressed: _isSaving ? null : _completeProfile,
                            style: ElevatedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(27),
                              ),
                            ),
                            child: _isSaving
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
                                      Text('Complete Profile'),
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
            ),
          ],
        ),
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  Widget _buildLabel(String main, String sub) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(main, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.text)),
          if (sub.isNotEmpty) Text(sub, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        ],
      ),
    );
  }
}
