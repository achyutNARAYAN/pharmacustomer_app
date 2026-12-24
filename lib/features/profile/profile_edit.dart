import 'package:flutter/material.dart';
import 'customer_address_screen.dart';

import '../../core/theme.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/atmospheric_background.dart';
import '../../core/widgets/circle_action_button.dart';

class ProfileDetails {
  const ProfileDetails({
    required this.name,
    required this.phoneNumber,
    required this.email,
    required this.address,
    required this.workAddress,
    required this.parentsAddress,
    this.profileImagePath,
  });

  final String name;
  final String phoneNumber;
  final String email;
  final String address;
  final String workAddress;
  final String parentsAddress;
  final String? profileImagePath;
}

class ProfileEdit extends StatefulWidget {
  const ProfileEdit({
    super.key,
    required this.details,
  });

  final ProfileDetails details;

  @override
  State<ProfileEdit> createState() => _ProfileEditState();
}

class _ProfileEditState extends State<ProfileEdit> {
  late final _name = TextEditingController(text: widget.details.name);
  late final _phone = TextEditingController(text: widget.details.phoneNumber);
  late final _email = TextEditingController(text: widget.details.email);
  late final _address = TextEditingController(text: widget.details.address);
  late final _workAddress = TextEditingController(text: widget.details.workAddress);
  late final _parentsAddress = TextEditingController(text: widget.details.parentsAddress);

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    _workAddress.dispose();
    _parentsAddress.dispose();
    super.dispose();
  }

  void _save() {
    if (_name.text.trim().isEmpty || _phone.text.trim().isEmpty) {
      AppToast.error(context, 'Name and phone number are required.');
      return;
    }
    Navigator.pop(context, ProfileDetails(
      name: _name.text.trim(),
      phoneNumber: _phone.text.trim(),
      email: _email.text.trim(),
      address: _address.text.trim(),
      workAddress: _workAddress.text.trim(),
      parentsAddress: _parentsAddress.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppTheme.background,
    body: Column(
      children: [
        const PharmaSubpageHeader(
          title: 'Edit profile',
          subtitle: 'Keep your contact and delivery information up to date',
        ),
        Expanded(
          child: AppTheme.constrainWidth(
            ListView(
              padding: EdgeInsets.fromLTRB(
                AppTheme.horizontalPadding(context),
                8,
                AppTheme.horizontalPadding(context),
                24,
              ),
              children: [
                Text('Personal details', style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 16),
                _field(_name, 'Full name', Icons.person_outline, textCapitalization: TextCapitalization.words),
                const SizedBox(height: 14),
                _field(_phone, 'Phone number', Icons.phone_outlined, keyboardType: TextInputType.phone),
                const SizedBox(height: 14),
                _field(_email, 'Email address (optional)', Icons.mail_outline, keyboardType: TextInputType.emailAddress),
                const SizedBox(height: 20),
                Text('Delivery addresses', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text('Saved addresses available at checkout.', style: Theme.of(context).textTheme.bodyMedium),
                    ),
                    TextButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => CustomerAddressManagementScreen(
                            userName: _name.text,
                            userPhone: _phone.text,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: const Text('Manage'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _field(_address, 'Home', Icons.home_outlined, minLines: 2, maxLines: 3),
                const SizedBox(height: 14),
                _field(_workAddress, 'Work', Icons.work_outline, minLines: 2, maxLines: 3),
                const SizedBox(height: 14),
                _field(_parentsAddress, 'Parent’s home', Icons.family_restroom_outlined, minLines: 2, maxLines: 3),
              ],
            ),
          ),
        ),
        PharmaFloatingBottomBar(
          child: ElevatedButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check_rounded),
            label: const Text('Save changes'),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(double.infinity, 52),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _field(
    TextEditingController controller,
    String label,
    IconData icon, {
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.none,
    int? minLines,
    int? maxLines = 1,
  }) => TextField(
    controller: controller,
    keyboardType: keyboardType,
    textCapitalization: textCapitalization,
    minLines: minLines,
    maxLines: maxLines,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: AppTheme.mutedText),
      alignLabelWithHint: minLines != null,
    ),
  );
}
