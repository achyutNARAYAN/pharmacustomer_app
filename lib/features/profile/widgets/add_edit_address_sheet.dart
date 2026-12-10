import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/app_toast.dart';
import '../models/customer_address.dart';
import 'location_picker_screen.dart';

/// Blinkit/Zepto-style modal sheet for adding or editing a delivery address.
///
/// Requires a real pinned map location or live GPS fix (no hardcoded coordinates)
/// and automatically populates all address fields from the confirmed location.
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
  static final RegExp _mobileRegex = RegExp(r'^[6-9]\d{9}$');
  static const Color _borderColor = Color(0xFFE2E8F0);
  static const Color _fieldFill = Color(0xFFF8FAFC);

  final _formKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();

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
  String? _pinnedHeadline;
  String? _pinnedSummary;
  bool _locationMissingError = false;
  bool _isLocating = false;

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
              : ''),
    );
    _contactMobile = TextEditingController(
      text: item != null && item.contactMobile.isNotEmpty
          ? item.contactMobile
          : widget.defaultContactMobile,
    );
    _isDefault = item?.isDefault ?? false;

    if (item != null && item.hasCoordinates) {
      _latitude = item.latitude;
      _longitude = item.longitude;
      _pinnedHeadline = [
        if (item.addressLine2.trim().isNotEmpty) item.addressLine2.trim(),
        if (item.city.trim().isNotEmpty) item.city.trim(),
      ].join(', ');
      if (_pinnedHeadline!.isEmpty) {
        _pinnedHeadline = 'Delivery location pinned';
      }
      _pinnedSummary = item.displayDetails;
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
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
  // Location & Auto-fill Logic
  // ---------------------------------------------------------------------------

  bool get _hasPinnedCoordinates =>
      _latitude != null &&
      _longitude != null &&
      _latitude!.isFinite &&
      _longitude!.isFinite &&
      !(_latitude == 0 && _longitude == 0);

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
            'Location permission is permanently denied. Enable it in settings.',
          );
          await Geolocator.openAppSettings();
        }
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );

      LocationPickResult result = LocationPickResult(
        latitude: position.latitude,
        longitude: position.longitude,
      );
      try {
        final placemarks = await placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        );
        if (placemarks.isNotEmpty) {
          result = LocationPickResult.fromPlacemark(
            latitude: position.latitude,
            longitude: position.longitude,
            placemark: placemarks.first,
          );
        }
      } catch (_) {}

      if (mounted) {
        _applyLocationResult(result);
      }
    } catch (_) {
      if (mounted) {
        AppToast.error(
          context,
          'Could not fetch GPS location. Try picking your pin on the map.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLocating = false);
      }
    }
  }

  Future<void> _openMapPicker() async {
    final typedParts = <String>[
      _addressLine2.text.trim(),
      _city.text.trim(),
      _state.text.trim(),
      _pinCode.text.trim(),
    ].where((s) => s.isNotEmpty).toList();

    final picked = await LocationPickerScreen.show(
      context,
      initialLatitude: _latitude,
      initialLongitude: _longitude,
      initialSearchQuery: typedParts.isNotEmpty ? typedParts.join(', ') : null,
    );

    if (picked != null && mounted) {
      _applyLocationResult(picked);
    }
  }

  void _applyLocationResult(LocationPickResult result) {
    setState(() {
      _latitude = result.latitude;
      _longitude = result.longitude;
      _locationMissingError = false;

      final headlineParts = <String>[
        if (result.addressLine2.isNotEmpty) result.addressLine2,
        if (result.city.isNotEmpty) result.city,
      ];
      _pinnedHeadline = headlineParts.isNotEmpty
          ? headlineParts.join(', ')
          : (result.addressLine1.isNotEmpty
              ? result.addressLine1
              : 'Delivery location pinned');

      _pinnedSummary = result.formattedAddress.isNotEmpty
          ? result.formattedAddress
          : '${result.latitude.toStringAsFixed(5)}, ${result.longitude.toStringAsFixed(5)}';

      // Automatically sync all form address fields with the confirmed pin location.
      if (result.addressLine1.isNotEmpty) {
        _addressLine1.text = result.addressLine1;
      } else if (result.addressLine2.isNotEmpty) {
        _addressLine1.text = result.addressLine2;
      }
      _addressLine2.text = result.addressLine2;
      _city.text = result.city;
      _state.text = result.state;
      _pinCode.text = result.pinCode;
    });
  }

  void _onSave() {
    if (!_hasPinnedCoordinates) {
      setState(() => _locationMissingError = true);
      AppToast.error(
        context,
        'Please pin your delivery location on the map or use GPS before saving.',
      );
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
      _formKey.currentState!.validate();
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    final pinVal = _pinCode.text.trim();
    if (!CustomerAddress.isValidPinFormat(pinVal)) {
      AppToast.error(context, 'Please enter a valid 6-digit PIN code.');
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
      latitude: _latitude!,
      longitude: _longitude!,
    );

    Navigator.pop(context, address);
  }

  // ---------------------------------------------------------------------------
  // UI Helpers (Blinkit / Zepto style)
  // ---------------------------------------------------------------------------

  InputDecoration _fieldDeco(
    String label,
    IconData icon, {
    String? hint,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: const TextStyle(
        fontSize: 13.5,
        color: AppTheme.mutedText,
        fontWeight: FontWeight.w500,
      ),
      hintStyle: const TextStyle(
        fontSize: 13,
        color: AppTheme.textDisabled,
      ),
      prefixIcon: Icon(icon, size: 19, color: AppTheme.primary),
      filled: true,
      fillColor: _fieldFill,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppTheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppTheme.error, width: 1.5),
      ),
    );
  }

  Widget _typeChip(AddressType type) {
    final isSelected = _selectedType == type;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedType = type),
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? AppTheme.primaryContainer : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? AppTheme.primary : _borderColor,
              width: isSelected ? 1.6 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                type.icon,
                size: 17,
                color: isSelected ? AppTheme.primary : AppTheme.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                type.displayName,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  color: isSelected ? AppTheme.primaryDark : AppTheme.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _locationPinCard() {
    final isPinned = _hasPinnedCoordinates;
    final showError = !isPinned && _locationMissingError;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: isPinned
            ? const Color(0xFFF3FBF9)
            : (showError ? AppTheme.errorBg : const Color(0xFFF8FAFC)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isPinned
              ? AppTheme.primary.withValues(alpha: 0.35)
              : (showError ? AppTheme.error : _borderColor),
          width: showError ? 1.5 : 1.1,
        ),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: _isLocating ? null : _openMapPicker,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: isPinned
                          ? AppTheme.primary
                          : (showError
                              ? AppTheme.error.withValues(alpha: 0.14)
                              : AppTheme.primaryContainer),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isPinned
                          ? Icons.location_on_rounded
                          : (showError
                              ? Icons.location_off_rounded
                              : Icons.add_location_alt_rounded),
                      size: 22,
                      color: isPinned
                          ? Colors.white
                          : (showError ? AppTheme.error : AppTheme.primary),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                isPinned
                                    ? (_pinnedHeadline ?? 'Delivery location pinned')
                                    : 'Pin delivery location *',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: showError ? AppTheme.error : AppTheme.text,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: AppTheme.primary.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                isPinned ? 'Change' : 'Pick on Map',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isPinned
                              ? (_pinnedSummary ?? 'Exact location confirmed')
                              : (showError
                                  ? 'Required: tap "Pick on Map" or "Use current location" to auto-fill address.'
                                  : 'Tap to drop pin on map & auto-fill your address'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            color: showError
                                ? AppTheme.error
                                : AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.75),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(15),
              ),
              border: Border(
                top: BorderSide(
                  color: isPinned
                      ? AppTheme.primary.withValues(alpha: 0.14)
                      : _borderColor,
                ),
              ),
            ),
            child: InkWell(
              onTap: _isLocating ? null : _locateAndAutoFill,
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(15),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_isLocating)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.primary,
                        ),
                      )
                    else
                      const Icon(
                        Icons.my_location_rounded,
                        size: 16,
                        color: AppTheme.primary,
                      ),
                    const SizedBox(width: 7),
                    Text(
                      _isLocating
                          ? 'Detecting current GPS location...'
                          : (isPinned
                              ? 'Use current GPS location instead'
                              : 'Use current GPS location'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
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

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
          color: AppTheme.mutedText,
        ),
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
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.92,
        ),
        child: Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Sticky Top Header ─────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isEditing
                                    ? 'Edit complete address'
                                    : 'Enter complete address',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.text,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              const SizedBox(height: 2),
                              const Text(
                                'Confirm map pin so fields auto-fill accurately',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            color: AppTheme.textSecondary,
                          ),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0xFFEDF2F7)),

              // ── Scrollable Form Body ──────────────────────────────────────
              Flexible(
                child: Form(
                  key: _formKey,
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _locationPinCard(),
                        const SizedBox(height: 18),

                        _sectionLabel('SAVE ADDRESS AS'),
                        Row(
                          children: [
                            _typeChip(AddressType.home),
                            const SizedBox(width: 8),
                            _typeChip(AddressType.work),
                            const SizedBox(width: 8),
                            _typeChip(AddressType.other),
                          ],
                        ),
                        const SizedBox(height: 18),

                        _sectionLabel('ADDRESS DETAILS'),
                        TextFormField(
                          controller: _addressLine1,
                          textCapitalization: TextCapitalization.words,
                          decoration: _fieldDeco(
                            'House / Flat / Building & Street *',
                            Icons.home_outlined,
                            hint: 'e.g. Flat 302, Saptagiri Tower',
                          ),
                          validator: (val) =>
                              (val == null || val.trim().isEmpty)
                                  ? 'House / Building / Street is required'
                                  : null,
                        ),
                        const SizedBox(height: 12),

                        TextFormField(
                          controller: _addressLine2,
                          textCapitalization: TextCapitalization.words,
                          decoration: _fieldDeco(
                            'Area / Sector / Locality',
                            Icons.signpost_outlined,
                            hint: 'e.g. Begumpet, Banjara Hills',
                          ),
                        ),
                        const SizedBox(height: 12),

                        TextFormField(
                          controller: _landmark,
                          textCapitalization: TextCapitalization.words,
                          decoration: _fieldDeco(
                            'Nearby Landmark (optional)',
                            Icons.near_me_outlined,
                            hint: 'e.g. Near Metro Station',
                          ),
                        ),
                        const SizedBox(height: 12),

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

                        TextFormField(
                          controller: _pinCode,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          buildCounter: (_, {
                            required currentLength,
                            required isFocused,
                            maxLength,
                          }) =>
                              null,
                          decoration: _fieldDeco(
                            'PIN Code *',
                            Icons.pin_drop_outlined,
                            hint: '6-digit PIN code',
                          ),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'PIN Code is required';
                            }
                            if (!CustomerAddress.isValidPinFormat(val)) {
                              return 'Enter a valid 6-digit PIN';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 18),

                        _sectionLabel('RECEIVER DETAILS'),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _contactName,
                                textCapitalization: TextCapitalization.words,
                                decoration: _fieldDeco(
                                  'Receiver Name *',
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
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                buildCounter: (_, {
                                  required currentLength,
                                  required isFocused,
                                  maxLength,
                                }) =>
                                    null,
                                decoration: _fieldDeco(
                                  'Phone Number *',
                                  Icons.phone_outlined,
                                  hint: '10 digits',
                                ),
                                validator: (val) {
                                  final mobile = val?.trim() ?? '';
                                  if (mobile.isEmpty) {
                                    return 'Mobile required';
                                  }
                                  if (!_mobileRegex.hasMatch(mobile)) {
                                    return 'Valid 10-digit mobile';
                                  }
                                  return null;
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        Material(
                          color: _fieldFill,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: const BorderSide(color: _borderColor),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: SwitchListTile.adaptive(
                            value: _isDefault,
                            activeTrackColor: AppTheme.primary,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 2,
                            ),
                            title: const Text(
                              'Set as default delivery address',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.text,
                              ),
                            ),
                            onChanged: (val) =>
                                setState(() => _isDefault = val),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // ── Sticky Bottom CTA ─────────────────────────────────────────
              Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: Color(0xFFEDF2F7))),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                    child: SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _onSave,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                        child: Text(
                          isEditing ? 'Update Address' : 'Save Address',
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
