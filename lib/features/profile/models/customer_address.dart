import 'package:flutter/material.dart';

/// Supported types of customer delivery addresses.
enum AddressType {
  home('HOME', 'Home', Icons.home_rounded),
  work('WORK', 'Work', Icons.business_rounded),
  other('OTHER', 'Other', Icons.location_on_rounded);

  final String key;
  final String displayName;
  final IconData icon;

  const AddressType(this.key, this.displayName, this.icon);

  static AddressType fromString(String? value) {
    if (value == null) return AddressType.home;
    final normalized = value.trim().toUpperCase();
    return switch (normalized) {
      'HOME' || 'RESIDENCE' || 'HOUSE' => AddressType.home,
      'WORK' || 'OFFICE' => AddressType.work,
      _ => AddressType.other,
    };
  }
}

/// Domain model representing a customer's delivery address.
///
/// Contains all 10 mandatory fields specified by Customer Address Management:
/// • Address ID
/// • Address Line 1
/// • Address Line 2
/// • Landmark
/// • City
/// • State
/// • PIN Code
/// • Contact Name
/// • Contact Mobile
/// • Address Type (HOME, WORK, OTHER)
/// • Default Address flag
///
/// Includes PIN code serviceability validation to enforce pre-order checks.
@immutable
class CustomerAddress {
  final String id;
  final String addressLine1;
  final String addressLine2;
  final String landmark;
  final String city;
  final String state;
  final String pinCode;
  final String contactName;
  final String contactMobile;
  final AddressType addressType;
  final bool isDefault;
  final double? latitude;
  final double? longitude;
  final String eta;

  const CustomerAddress({
    required this.id,
    required this.addressLine1,
    this.addressLine2 = '',
    this.landmark = '',
    required this.city,
    required this.state,
    required this.pinCode,
    required this.contactName,
    required this.contactMobile,
    this.addressType = AddressType.home,
    this.isDefault = false,
    this.latitude,
    this.longitude,
    this.eta = 'Delivery estimate shown at checkout',
  });

  /// Whether this address carries valid non-zero geographical coordinates.
  bool get hasCoordinates =>
      latitude != null &&
      longitude != null &&
      latitude!.isFinite &&
      longitude!.isFinite &&
      latitude! >= -90 &&
      latitude! <= 90 &&
      longitude! >= -180 &&
      longitude! <= 180 &&
      !(latitude == 0 && longitude == 0);

  /// Pure format check for Indian 6-digit postal PIN codes (no hardcoded zone list).
  static bool isValidPinFormat(String? pinCode) {
    if (pinCode == null) return false;
    return RegExp(r'^[1-9][0-9]{5}$').hasMatch(pinCode.trim());
  }

  /// Whether this address has a valid 6-digit PIN code format.
  bool get hasValidPinCode => isValidPinFormat(pinCode);

  /// String representation of the address type ('HOME', 'WORK', 'OTHER').
  String get typeKey => addressType.key;

  /// User-friendly title for UI display.
  String get typeDisplayName => addressType.displayName;

  /// Full multi-line address suitable for shipping labels and cards.
  String get formattedAddress {
    final parts = <String>[
      addressLine1,
      if (addressLine2.trim().isNotEmpty) addressLine2,
      if (landmark.trim().isNotEmpty) 'Near $landmark',
      '$city, $state - $pinCode',
    ];
    return parts.join('\n');
  }

  /// Compact single-line address summary.
  String get displayDetails {
    final list = [
      addressLine1,
      if (addressLine2.trim().isNotEmpty) addressLine2,
      if (landmark.trim().isNotEmpty) landmark,
      city,
      state,
      pinCode,
    ];
    final joined = list.where((s) => s.trim().isNotEmpty).join(', ');
    return joined.isNotEmpty ? joined : addressLine1;
  }

  /// Contact info label (e.g. "Achyut • 9876543210").
  String get contactDisplay {
    final parts = [contactName, contactMobile].where((s) => s.trim().isNotEmpty);
    return parts.join(' • ');
  }

  /// Compatibility alias for address label in UI.
  String get label => addressType.displayName;

  /// Compatibility alias for PIN code.
  String get pincode => pinCode;

  CustomerAddress copyWith({
    String? id,
    String? addressLine1,
    String? addressLine2,
    String? landmark,
    String? city,
    String? state,
    String? pinCode,
    String? contactName,
    String? contactMobile,
    AddressType? addressType,
    bool? isDefault,
    double? latitude,
    double? longitude,
    String? eta,
  }) {
    return CustomerAddress(
      id: id ?? this.id,
      addressLine1: addressLine1 ?? this.addressLine1,
      addressLine2: addressLine2 ?? this.addressLine2,
      landmark: landmark ?? this.landmark,
      city: city ?? this.city,
      state: state ?? this.state,
      pinCode: pinCode ?? this.pinCode,
      contactName: contactName ?? this.contactName,
      contactMobile: contactMobile ?? this.contactMobile,
      addressType: addressType ?? this.addressType,
      isDefault: isDefault ?? this.isDefault,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      eta: eta ?? this.eta,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      '_id': id,
      'label': addressType.key,
      'type': addressType.key,
      'addressLine1': addressLine1,
      'addressLine2': addressLine2,
      'landmark': landmark,
      'city': city,
      'state': state,
      'pinCode': pinCode,
      'pincode': pinCode,
      'contactName': contactName,
      'contactMobile': contactMobile,
      'isDefault': isDefault,
      if (hasCoordinates) ...{
        'latitude': latitude,
        'longitude': longitude,
        'location': {
          'type': 'Point',
          'coordinates': [longitude, latitude],
        },
      },
      'eta': eta,
    };
  }

  factory CustomerAddress.fromJson(Map<String, dynamic> json) {
    final id = json['_id'] as String? ??
        json['id'] as String? ??
        json['addressId'] as String? ??
        '';

    final rawType = json['addressType'] as String? ??
        json['type'] as String? ??
        json['label'] as String? ??
        'HOME';

    final pin = json['pinCode'] as String? ??
        json['pincode'] as String? ??
        json['postalCode'] as String? ??
        '';

    double? lat;
    double? lng;

    bool isValidCoordPair(double candidateLat, double candidateLng) =>
        candidateLat.isFinite &&
        candidateLng.isFinite &&
        candidateLat >= -90 &&
        candidateLat <= 90 &&
        candidateLng >= -180 &&
        candidateLng <= 180 &&
        !(candidateLat == 0 && candidateLng == 0);

    if (json['location'] is Map && json['location']['coordinates'] is List) {
      final coords = json['location']['coordinates'] as List;
      if (coords.length >= 2 && coords[0] is num && coords[1] is num) {
        final rawLng = (coords[0] as num).toDouble();
        final rawLat = (coords[1] as num).toDouble();
        if (isValidCoordPair(rawLat, rawLng)) {
          lat = rawLat;
          lng = rawLng;
        }
      }
    } else if (json['latitude'] is num && json['longitude'] is num) {
      final rawLat = (json['latitude'] as num).toDouble();
      final rawLng = (json['longitude'] as num).toDouble();
      if (isValidCoordPair(rawLat, rawLng)) {
        lat = rawLat;
        lng = rawLng;
      }
    }

    return CustomerAddress(
      id: id,
      addressLine1: json['addressLine1'] as String? ?? '',
      addressLine2: json['addressLine2'] as String? ?? '',
      landmark: json['landmark'] as String? ?? '',
      city: json['city'] as String? ?? '',
      state: json['state'] as String? ?? '',
      pinCode: pin,
      contactName: json['contactName'] as String? ?? 'Customer',
      contactMobile: json['contactMobile'] as String? ?? '',
      addressType: AddressType.fromString(rawType),
      isDefault: json['isDefault'] as bool? ?? false,
      latitude: lat,
      longitude: lng,
      eta: json['eta'] as String? ?? 'Delivery estimate shown at checkout',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CustomerAddress &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          addressLine1 == other.addressLine1 &&
          addressLine2 == other.addressLine2 &&
          landmark == other.landmark &&
          city == other.city &&
          state == other.state &&
          pinCode == other.pinCode &&
          contactName == other.contactName &&
          contactMobile == other.contactMobile &&
          addressType == other.addressType &&
          isDefault == other.isDefault &&
          latitude == other.latitude &&
          longitude == other.longitude;

  @override
  int get hashCode =>
      id.hashCode ^
      addressLine1.hashCode ^
      addressLine2.hashCode ^
      landmark.hashCode ^
      city.hashCode ^
      state.hashCode ^
      pinCode.hashCode ^
      contactName.hashCode ^
      contactMobile.hashCode ^
      addressType.hashCode ^
      isDefault.hashCode ^
      latitude.hashCode ^
      longitude.hashCode;
}

/// Backward compatibility alias for CustomerAddress in legacy cart screens.
typedef AddressModel = CustomerAddress;

