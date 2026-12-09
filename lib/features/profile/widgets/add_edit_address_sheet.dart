import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import '../../../core/theme.dart';
import '../../../core/utils/pincode_validator.dart';
import '../../../core/widgets/app_toast.dart';
import '../models/customer_address.dart';

/// Modal sheet or dialog for adding or editing a customer delivery address.
///
/// Features:
/// • Address Type selector: HOME, WORK, OTHER
/// • Full 10-field address capture (Line 1, Line 2, Landmark, City, State, PIN, Contact Name, Contact Phone, Type, Default)
/// • Real-time PIN code serviceability validation with feedback
/// • GPS auto-fill with geocoding
class AddEditAddressSheet extends StatefulWidget {
  final CustomerAddress? initialAddress;
  final String defaultContactName;
  final String defaultContactMobile;

  const AddEditAddressSheet({
    super.key,
    this.initialAddress,
    this.defaultContactName = '',
    this.defaultContactMobile = '',
  });

  static Future<CustomerAddress?> show(
    BuildContext context, {
    CustomerAddress? initialAddress,
    String defaultContactName = '',
    String defaultContactMobile = '',
  }) {
    return showModalBottomSheet<CustomerAddress>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddEditAddressSheet(
        initialAddress: initialAddress,
        defaultContactName: defaultContactName,
        defaultContactMobile: defaultContactMobile,
      ),
    );
  }

  @override
  State<AddEditAddressSheet> createState() => _AddEditAddressSheetState();
}

class _AddEditAddressSheetState extends State<AddEditAddressSheet> {
  // ---------------------------------------------------------------------------
  // Config / constants
  // ---------------------------------------------------------------------------

  /// Agar true hai to unserviceable PIN code par address save nahi hoga.
  /// Business requirement ke hisaab se change karo.
  static const bool _blockUnserviceablePin = false;

  /// GPS use na hone par fallback coordinates (Hyderabad).
  /// FIX: pehle latitude/longitude swap the (78.46 / 17.44).
  /// Hyderabad: latitude = 17.44, longitude = 78.46.
  static const double _fallbackLatitude = 17.44;
  static const double _fallbackLongitude = 78.46;

  /// Indian mobile number: 10 digits, 6-9 se start hona chahiye.
  static final RegExp _mobileRegex = RegExp(r'^[6-9]\d{9}$');

  static const Color _borderColor = Color(0xFFD7E8EC);
  static const Color _fieldFill = Color(0xFFF7FBFB);

  // ---------------------------------------------------------------------------
  // State
  // ---------------------------------------------------------------------------

  final _formKey = GlobalKey<FormState>();

  late AddressType _selectedType;
  late final TextEditingController _addressLine1;
  late final TextEditingController _addressLine2;
  late final TextEditingController _landmark;
  late final TextEditingController _city;
  late final TextEditingController _state;
  late final TextEditingController _pinCode;
  late final TextEditingController _contactName;
  late final TextEditingController _contactMobile;

  late bool _isDefault;
  double? _latitude;
  double? _longitude;
  bool _isLocating = false;
  PincodeValidationResult? _pincodeResult;

  @override
  void initState() {
    super.initState();
    final item = widget.initialAddress;

    _selectedType = item?.addressType ?? AddressType.home;
    _addressLine1 = TextEditingController(text: item?.addressLine1 ?? '');
    _addressLine2 = TextEditingController(text: item?.addressLine2 ?? '');
    _landmark = TextEditingController(text: item?.landmark ?? '');
    _city = TextEditingController(text: item?.city ?? '');
    _state = TextEditingController(text: item?.state ?? '');
    _pinCode = TextEditingController(text: item?.pinCode ?? '');
    _contactName = TextEditingController(
      text: item != null && item.contactName.isNotEmpty
          ? item.contactName
          : (widget.defaultContactName.isNotEmpty
                ? widget.defaultContactName
                : 'Customer'),
    );
    _contactMobile = TextEditingController(
      text: item != null && item.contactMobile.isNotEmpty
          ? item.contactMobile
          : widget.defaultContactMobile,
    );
    _isDefault = item?.isDefault ?? false;
    _latitude = item?.latitude;
    _longitude = item?.longitude;

    if (_pinCode.text.isNotEmpty) {
      _pincodeResult = PincodeValidator.validate(_pinCode.text);
    }
  }

  @override
  void dispose() {
    _addressLine1.dispose();
    _addressLine2.dispose();
    _landmark.dispose();
    _city.dispose();
    _state.dispose();
    _pinCode.dispose();
    _contactName.dispose();
    _contactMobile.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Logic
  // ---------------------------------------------------------------------------

  void _onPinCodeChanged(String value) {
    setState(() {
      if (value.trim().length >= 6) {
        _pincodeResult = PincodeValidator.validate(value);
      } else {
        _pincodeResult = null;
      }
    });
  }

  Future<void> _locateAndAutoFill() async {
    setState(() => _isLocating = true);

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          AppToast.info(context, 'Please enable GPS / location service.');
        }
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            AppToast.error(context, 'Location permission denied.');
          }
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          AppToast.error(
            context,
            'Location permission is permanently denied. Please allow in app settings.',
          );
        }
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );

      _latitude = position.latitude;
      _longitude = position.longitude;

      final placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
      if (placemarks.isNotEmpty && mounted) {
        final p = placemarks.first;

        if (_addressLine1.text.isEmpty) {
          final street = [
            p.name,
            p.street,
            p.subThoroughfare,
            p.thoroughfare,
          ].where((s) => s != null && s.trim().isNotEmpty).toSet().join(', ');
          _addressLine1.text = street.isNotEmpty ? street : (p.name ?? '');
        }

        if (_addressLine2.text.isEmpty) {
          final locality = [
            p.subLocality,
            p.locality,
          ].where((s) => s != null && s.trim().isNotEmpty).toSet().join(', ');
          _addressLine2.text = locality;
        }

        if (p.locality != null && p.locality!.isNotEmpty) {
          _city.text = p.locality!;
        }
        if (p.administrativeArea != null && p.administrativeArea!.isNotEmpty) {
          _state.text = p.administrativeArea!;
        }
        if (p.postalCode != null && p.postalCode!.isNotEmpty) {
          _pinCode.text = p.postalCode!;
          _onPinCodeChanged(p.postalCode!);
        }
      }
    } catch (_) {
      if (mounted) {
        AppToast.error(
          context,
          'Could not fetch GPS location. Please enter manually.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLocating = false);
      }
    }
  }

  void _onSave() {
    if (!_formKey.currentState!.validate()) return;

    final pinVal = _pinCode.text.trim();
    final result = PincodeValidator.validate(pinVal);
    if (!result.isValidFormat) {
      AppToast.error(context, 'Please enter a valid 6-digit PIN code.');
      return;
    }

    // Optional: unserviceable PIN par save rokna.
    if (_blockUnserviceablePin && !result.isServiceable) {
      AppToast.error(
        context,
        'Delivery is not available for this PIN code yet.',
      );
      return;
    }

    final address = CustomerAddress(
      id: widget.initialAddress?.id ?? '',
      addressType: _selectedType,
      addressLine1: _addressLine1.text.trim(),
      addressLine2: _addressLine2.text.trim(),
      landmark: _landmark.text.trim(),
      city: _city.text.trim(),
      state: _state.text.trim(),
      pinCode: pinVal,
      contactName: _contactName.text.trim().isNotEmpty
          ? _contactName.text.trim()
          : (widget.defaultContactName.isNotEmpty
                ? widget.defaultContactName
                : 'Customer'),
      contactMobile: _contactMobile.text.trim().isNotEmpty
          ? _contactMobile.text.trim()
          : widget.defaultContactMobile,
      isDefault: _isDefault,
      // FIX: lat/long ka order sahi kiya (pehle ulta tha).
      latitude: _latitude ?? _fallbackLatitude,
      longitude: _longitude ?? _fallbackLongitude,
    );

    Navigator.pop(context, address);
  }

  // ---------------------------------------------------------------------------
  // UI helpers
  // ---------------------------------------------------------------------------

  InputDecoration _fieldDeco(
    String label,
    IconData icon, {
    String? hint,
    Widget? suffix,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, size: 20, color: AppTheme.primary),
      suffixIcon: suffix,
      filled: true,
      fillColor: _fieldFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.primary, width: 1.6),
      ),
    );
  }

  Widget _typeButton(AddressType type) {
    final isSelected = _selectedType == type;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedType = type),
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected
                ? AppTheme.primary.withValues(alpha: 0.12)
                : _fieldFill,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              // FIX: unnecessary `BorderSide(...).color` hata diya.
              color: isSelected ? AppTheme.primary : _borderColor,
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                type.icon,
                size: 18,
                color: isSelected ? AppTheme.primary : AppTheme.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                type.key,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  color: isSelected ? AppTheme.primary : AppTheme.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _serviceabilityBanner() {
    final result = _pincodeResult!;
    final serviceable = result.isServiceable;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: serviceable ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: serviceable
              ? const Color(0xFF81C784)
              : const Color(0xFFE57373),
        ),
      ),
      child: Row(
        children: [
          Icon(
            serviceable
                ? Icons.check_circle_rounded
                : Icons.error_outline_rounded,
            size: 18,
            color: serviceable
                ? const Color(0xFF2E7D32)
                : const Color(0xFFC62828),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              serviceable
                  ? 'This PIN is in a listed delivery zone. Store availability is checked at checkout.'
                  : 'This PIN is outside the listed zones. Store availability is checked at checkout.',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: serviceable
                    ? const Color(0xFF2E7D32)
                    : const Color(0xFFC62828),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isEditing = widget.initialAddress != null;

    return Material(
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + bottomInset),
            child: Form(
              key: _formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Drag handle
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),

                    // Header
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            isEditing
                                ? Icons.edit_location_alt_outlined
                                : Icons.add_location_alt_outlined,
                            color: AppTheme.primary,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            isEditing
                                ? 'Edit Delivery Address'
                                : 'Add New Delivery Address',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.text,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Auto-locate GPS Button
                    OutlinedButton.icon(
                      onPressed: _isLocating ? null : _locateAndAutoFill,
                      icon: _isLocating
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location_rounded, size: 18),
                      label: Text(
                        _isLocating
                            ? 'Detecting current GPS...'
                            : 'Use current location',
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.primary,
                        side: const BorderSide(color: AppTheme.primary),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        minimumSize: const Size.fromHeight(42),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Address Type: HOME | WORK | OTHER
                    const Text(
                      'ADDRESS TYPE',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: AppTheme.mutedText,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _typeButton(AddressType.home),
                        const SizedBox(width: 8),
                        _typeButton(AddressType.work),
                        const SizedBox(width: 8),
                        _typeButton(AddressType.other),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Address Line 1
                    TextFormField(
                      controller: _addressLine1,
                      textCapitalization: TextCapitalization.words,
                      decoration: _fieldDeco(
                        'Address Line 1 *',
                        Icons.home_outlined,
                        hint: 'Flat / House No., Apartment, Building',
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return 'Address Line 1 is required';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),

                    // Address Line 2
                    TextFormField(
                      controller: _addressLine2,
                      textCapitalization: TextCapitalization.words,
                      decoration: _fieldDeco(
                        'Address Line 2',
                        Icons.signpost_outlined,
                        hint: 'Street, Sector, Area',
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Landmark
                    TextFormField(
                      controller: _landmark,
                      textCapitalization: TextCapitalization.words,
                      decoration: _fieldDeco(
                        'Landmark',
                        Icons.near_me_outlined,
                        hint: 'Nearby hospital, park, school',
                      ),
                    ),
                    const SizedBox(height: 12),

                    // City & State
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _city,
                            textCapitalization: TextCapitalization.words,
                            decoration: _fieldDeco(
                              'City *',
                              Icons.location_city_outlined,
                            ),
                            validator: (val) =>
                                (val == null || val.trim().isEmpty)
                                ? 'City required'
                                : null,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _state,
                            textCapitalization: TextCapitalization.words,
                            decoration: _fieldDeco(
                              'State *',
                              Icons.map_outlined,
                            ),
                            validator: (val) =>
                                (val == null || val.trim().isEmpty)
                                ? 'State required'
                                : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // PIN Code & Serviceability Feedback
                    TextFormField(
                      controller: _pinCode,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      // FIX: sirf digits allowed.
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      buildCounter:
                          (
                            _, {
                            required currentLength,
                            required isFocused,
                            maxLength,
                          }) => null,
                      decoration: _fieldDeco(
                        'PIN Code *',
                        Icons.pin_drop_outlined,
                        hint: '6-digit PIN code (e.g. 500034)',
                      ),
                      onChanged: _onPinCodeChanged,
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return 'PIN Code is required';
                        }
                        if (!PincodeValidator.isValidFormat(val)) {
                          return 'Enter a valid 6-digit PIN';
                        }
                        return null;
                      },
                    ),

                    // Real-time Serviceability Status Banner
                    if (_pincodeResult != null) ...[
                      const SizedBox(height: 8),
                      _serviceabilityBanner(),
                    ],
                    const SizedBox(height: 12),

                    // Contact Details
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _contactName,
                            textCapitalization: TextCapitalization.words,
                            decoration: _fieldDeco(
                              'Contact Name *',
                              Icons.person_outline,
                            ),
                            validator: (val) =>
                                (val == null || val.trim().isEmpty)
                                ? 'Name required'
                                : null,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: _contactMobile,
                            keyboardType: TextInputType.phone,
                            maxLength: 10,
                            // FIX: sirf digits allowed.
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            buildCounter:
                                (
                                  _, {
                                  required currentLength,
                                  required isFocused,
                                  maxLength,
                                }) => null,
                            decoration: _fieldDeco(
                              'Contact Mobile *',
                              Icons.phone_outlined,
                              hint: '10 digits',
                            ),
                            // FIX: regex validation (6-9 se start, 10 digits).
                            validator: (val) {
                              final mobile = val?.trim() ?? '';
                              if (mobile.isEmpty) {
                                return 'Mobile required';
                              }
                              if (!_mobileRegex.hasMatch(mobile)) {
                                return 'Enter valid 10-digit number';
                              }
                              return null;
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Default Address Switch
                    Material(
                      color: Colors.transparent,
                      child: SwitchListTile.adaptive(
                        value: _isDefault,
                        activeTrackColor: AppTheme.primary,
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Set as default delivery address',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: const Text(
                          'Used as default for express deliveries & orders',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.mutedText,
                          ),
                        ),
                        onChanged: (val) => setState(() => _isDefault = val),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Save Button
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _onSave,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 0,
                        ),
                        child: const Text(
                          'Save Address',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
