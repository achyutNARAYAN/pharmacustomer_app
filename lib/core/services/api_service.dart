import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import '../constants/api_constants.dart';
import '../errors/failures.dart';
import '../logging/app_logger.dart';
import '../network/api_client.dart';

/// Unified endpoint facade delegating HTTP transport to [ApiClient].
class ApiService {
  static final ApiClient _api = ApiClient.shared;
  static AppLogger? logger;
  static String? _currentCustomerId;
  static Map<String, dynamic>? _cachedCustomerProfile;

  static void setHttpClient(http.Client client) {
    _api.setHttpClient(client);
  }

  static String? _extractBusinessCustomerId([String? tokenToParse]) {
    final t = tokenToParse ?? _api.token;
    if (t == null || t.isEmpty) return null;
    try {
      final parts = t.split('.');
      if (parts.length == 3) {
        final payload = parts[1];
        final normalized = base64Url.normalize(payload);
        final decoded = utf8.decode(base64Url.decode(normalized));
        final data = jsonDecode(decoded) as Map<String, dynamic>;
        final custId = data['customerId'] as String?;
        if (custId != null && custId.isNotEmpty) {
          return custId;
        }
      }
    } catch (_) {}
    return null;
  }

  static void setCustomerId(String? id) {
    if (id != null && id.isNotEmpty && id != 'me' && id != 'u_customer') {
      final bizId = _extractBusinessCustomerId();
      // If we already have a business customer ID (e.g. CUST-2026-0003), do not overwrite it with a 24-hex Mongo ID
      if (bizId != null && RegExp(r'^[0-9a-fA-F]{24}$').hasMatch(id)) {
        _currentCustomerId = bizId;
      } else {
        _currentCustomerId = id;
      }
    }
  }

  static String? get currentCustomerId {
    final bizId = _extractBusinessCustomerId() ?? _cachedCustomerProfile?['customerId'] as String?;
    if (bizId != null && bizId.isNotEmpty) {
      return bizId;
    }
    return _currentCustomerId;
  }

  static Map<String, dynamic>? get cachedCustomerProfile => _cachedCustomerProfile;

  static void setCachedCustomerProfile(Map<String, dynamic>? profile) {
    _cachedCustomerProfile = profile;
    if (profile != null) {
      final custId = profile['customerId'] as String? ?? profile['_id'] as String? ?? profile['id'] as String?;
      if (custId != null && custId.isNotEmpty) {
        setCustomerId(custId);
      }
    }
  }

  static void clearCachedCustomerProfile() {
    _cachedCustomerProfile = null;
    _currentCustomerId = null;
  }

  static String _resolveCustomerId(String? id) {
    final tokenBizId = _extractBusinessCustomerId();
    final cacheBizId = _cachedCustomerProfile?['customerId'] as String?;
    final canonicalBizId = tokenBizId ?? cacheBizId;

    if (id != null && id.isNotEmpty && id != 'me' && id != 'u_customer') {
      // If a 24-character MongoDB hex ID is passed, but we know the business customerId (CUST-...),
      // use the canonical business customer ID!
      if (canonicalBizId != null && RegExp(r'^[0-9a-fA-F]{24}$').hasMatch(id)) {
        return canonicalBizId;
      }
      return id;
    }

    if (canonicalBizId != null && canonicalBizId.isNotEmpty) {
      return canonicalBizId;
    }

    final cur = _currentCustomerId;
    if (cur != null && cur.isNotEmpty && cur != 'me' && cur != 'u_customer') {
      return cur;
    }
    return '';
  }

  static void setToken(String? token) {
    final effectiveToken = (token != null && token.isNotEmpty) ? token : null;
    _api.setToken(effectiveToken);
    if (effectiveToken != null) {
      final bizId = _extractBusinessCustomerId(effectiveToken);
      if (bizId != null && bizId.isNotEmpty) {
        _currentCustomerId = bizId;
      } else {
        try {
          final parts = effectiveToken.split('.');
          if (parts.length == 3) {
            final payload = parts[1];
            final normalized = base64Url.normalize(payload);
            final decoded = utf8.decode(base64Url.decode(normalized));
            final data = jsonDecode(decoded) as Map<String, dynamic>;
            final extractedId = data['customerId'] as String? ??
                data['_id'] as String? ??
                data['id'] as String? ??
                data['userId'] as String? ??
                data['sub'] as String?;
            if (extractedId != null && extractedId.isNotEmpty && extractedId != 'me') {
              _currentCustomerId = extractedId;
            }
          }
        } catch (_) {}
      }
    } else {
      _currentCustomerId = null;
    }
  }

  static String? get token => _api.token;

  // ── Raw HTTP Primitives (delegated to ApiClient) ──────────────────────────

  static Future<dynamic> get(String endpoint, {Map<String, dynamic>? queryParameters}) =>
      _api.get(endpoint, queryParameters: queryParameters);

  static Future<dynamic> post(
    String endpoint, {
    dynamic body,
    Map<String, String>? headers,
  }) =>
      _api.post(endpoint, body: body, headers: headers);

  static Future<dynamic> patch(String endpoint, {dynamic body}) =>
      _api.patch(endpoint, body: body);

  static Future<dynamic> delete(String endpoint) => _api.delete(endpoint);

  // ── 1. Auth & OTP Endpoints ───────────────────────────────────────────────

  /// Send 6-digit OTP to Indian mobile number (Redis 5-min TTL, 60s cooldown)
  static Future<Map<String, dynamic>> sendOtp(String mobileNumber) async {
    final res = await post(ApiConstants.sendOtp, body: {'mobileNumber': mobileNumber});
    return res is Map<String, dynamic> ? res : {'mobileNumber': mobileNumber};
  }

  /// Extracts a dev/test OTP returned by the backend `send-otp` response, if present.
  static String? extractDevOtp(Map<String, dynamic> res) {
    final nested = res['data'] is Map ? res['data'] as Map : null;
    final raw = (res['devOtp'] ?? res['otp'] ?? nested?['devOtp'] ?? nested?['otp'])
        ?.toString()
        .trim();
    return (raw != null && raw.isNotEmpty) ? raw : null;
  }

  /// Verify OTP and store bearer JWT token
  static Future<Map<String, dynamic>> verifyOtp(String mobileNumber, String otp) async {
    final res = await post(ApiConstants.verifyOtp, body: {'mobileNumber': mobileNumber, 'otp': otp});
    if (res is Map<String, dynamic>) {
      // Do not carry a previous account's profile into a successful OTP session.
      clearCachedCustomerProfile();
      final tokenStr = res['token'] as String?;
      if (tokenStr != null && tokenStr.isNotEmpty) {
        setToken(tokenStr);
      }
      final cust = res['customer'] as Map<String, dynamic>?;
      if (cust != null) {
        setCachedCustomerProfile(cust);
      }
      final custId = cust?['customerId'] as String? ?? cust?['_id'] as String? ?? cust?['id'] as String?;
      if (custId != null && custId.isNotEmpty) {
        setCustomerId(custId);
      }
      return res;
    }
    return {};
  }

  /// Complete profile registration for new customer
  static Future<Map<String, dynamic>> registerCustomer({
    required String mobileNumber,
    required String fullName,
    String? email,
    String? dob,
    String? gender,
    bool termsAccepted = true,
    bool privacyPolicyAccepted = true,
  }) async {
    final body = <String, dynamic>{
      'mobileNumber': mobileNumber,
      'fullName': fullName,
      'termsAccepted': termsAccepted,
      'privacyPolicyAccepted': privacyPolicyAccepted,
    };
    if (email != null && email.isNotEmpty) body['email'] = email;
    if (dob != null && dob.isNotEmpty) body['dob'] = dob;
    if (gender != null && gender.isNotEmpty) body['gender'] = gender.toUpperCase();

    final res = await post(ApiConstants.register, body: body);
    if (res is Map<String, dynamic>) {
      final tokenStr = res['token'] as String?;
      if (tokenStr != null && tokenStr.isNotEmpty) {
        setToken(tokenStr);
      }
      final cust = (res['customer'] is Map
          ? res['customer']
          : (res['data'] is Map ? res['data'] : res)) as Map<String, dynamic>?;
      if (cust != null) {
        setCachedCustomerProfile(cust);
      }
      final custId = cust?['customerId'] as String? ?? cust?['_id'] as String? ?? cust?['id'] as String?;
      if (custId != null && custId.isNotEmpty) {
        setCustomerId(custId);
      }
      return res;
    }
    return {};
  }

  // ── 2. Medicine Catalogue Endpoints ───────────────────────────────────────

  /// Search & filter central medicine catalogue
  static Future<List<Map<String, dynamic>>> searchMedicines({
    String? search,
    String? category,
    int page = 1,
    int limit = 20,
  }) async {
    final params = <String, dynamic>{
      'page': page,
      'limit': limit,
    };
    if (search != null && search.isNotEmpty) params['search'] = search;
    if (category != null && category.isNotEmpty) params['category'] = category;

    final res = await get(ApiConstants.medicines, queryParameters: params);
    if (res is List) {
      return res.whereType<Map<String, dynamic>>().toList();
    }
    return [];
  }

  /// Fetch all active catalogue pages (handles backend pagination such as limit=20 / total=29).
  static Future<List<Map<String, dynamic>>> fetchAllMedicines({
    int pageSize = 50,
    int maxPages = 10,
  }) async {
    final all = <Map<String, dynamic>>[];
    final seenIds = <String>{};

    for (var page = 1; page <= maxPages; page++) {
      final batch = await searchMedicines(page: page, limit: pageSize);
      if (batch.isEmpty) break;

      var addedInPage = 0;
      for (final item in batch) {
        final rawId = item['_id'] ?? item['id'] ?? item['medicineCode'] ?? item['name'];
        final key = rawId?.toString().trim() ?? '';
        if (key.isEmpty || seenIds.add(key)) {
          all.add(item);
          addedInPage++;
        }
      }

      // Stop when no new records arrived or fewer than default backend page size (20) returned.
      if (addedInPage == 0 || batch.length < 20) {
        break;
      }
    }

    return all;
  }

  /// Get comprehensive details of a single medicine
  static Future<Map<String, dynamic>?> getMedicineById(String id) async {
    final res = await get(ApiConstants.medicineDetail(id));
    return res is Map<String, dynamic> ? res : null;
  }

  // ── 3. Customer Profile & Family Patients ─────────────────────────────────

  /// Get full customer profile (Includes addresses & family members)
  static Future<Map<String, dynamic>?> getCustomerProfile([String? customerId]) async {
    final targetId = _resolveCustomerId(customerId);
    if (targetId.isEmpty) return _cachedCustomerProfile;
    try {
      final res = await get(ApiConstants.customerProfile(targetId));
      if (res is Map<String, dynamic>) {
        final cust = res['customer'] is Map<String, dynamic>
            ? res['customer'] as Map<String, dynamic>
            : (res['data'] is Map<String, dynamic>
                ? (res['data']['customer'] is Map<String, dynamic>
                    ? res['data']['customer'] as Map<String, dynamic>
                    : res['data'] as Map<String, dynamic>)
                : res);
        setCachedCustomerProfile(cust);
        return cust;
      }
    } catch (_) {
      if (_cachedCustomerProfile != null) return _cachedCustomerProfile;
    }
    return _cachedCustomerProfile;
  }

  /// Update primary customer profile
  static Future<dynamic> updateCustomerProfile(String? customerId, {String? fullName, String? email}) async {
    final targetId = _resolveCustomerId(customerId);
    if (targetId.isEmpty) return null;
    final body = <String, dynamic>{};
    if (fullName != null) body['fullName'] = fullName;
    if (email != null) body['email'] = email;
    return await patch(ApiConstants.customerProfile(targetId), body: body);
  }

  /// Add delivery address with GeoJSON coordinates [longitude, latitude]
  static Future<dynamic> addAddress(
    String? customerId, {
    required String label,
    required String addressLine1,
    String? addressLine2,
    String? landmark,
    required String city,
    required String state,
    required String pincode,
    String? contactName,
    String? contactMobile,
    double? longitude,
    double? latitude,
    bool isDefault = false,
  }) async {
    final targetId = _resolveCustomerId(customerId);
    if (targetId.isEmpty) {
      throw const ValidationFailure('Customer ID is required. Please ensure you are logged in.');
    }
    final hasCoords = latitude != null &&
        longitude != null &&
        latitude.isFinite &&
        longitude.isFinite &&
        !(latitude == 0 && longitude == 0);
    final body = {
      'label': label,
      'addressLine1': addressLine1,
      if (addressLine2 != null && addressLine2.isNotEmpty) 'addressLine2': addressLine2,
      if (landmark != null && landmark.isNotEmpty) 'landmark': landmark,
      'city': city,
      'state': state,
      'pinCode': pincode,
      'pincode': pincode,
      'contactName': contactName ?? 'Customer',
      'contactMobile': contactMobile ?? '',
      if (hasCoords) ...{
        'latitude': latitude,
        'longitude': longitude,
        'location': {
          'type': 'Point',
          'coordinates': [longitude, latitude],
        },
      },
      'isDefault': isDefault,
    };
    return await post(ApiConstants.customerAddresses(targetId), body: body);
  }

  /// Update existing delivery address (PATCH /customers/{customerId}/addresses/{addressId})
  static Future<dynamic> updateAddress(
    String? customerId,
    String addressId, {
    String? label,
    String? addressLine1,
    String? addressLine2,
    String? landmark,
    String? city,
    String? state,
    String? pincode,
    String? contactName,
    String? contactMobile,
    double? longitude,
    double? latitude,
    bool? isDefault,
  }) async {
    final targetId = _resolveCustomerId(customerId);
    if (targetId.isEmpty) {
      throw const ValidationFailure('Customer ID is required. Please ensure you are logged in.');
    }
    final body = <String, dynamic>{};
    if (label != null && label.isNotEmpty) body['label'] = label;
    if (addressLine1 != null && addressLine1.isNotEmpty) body['addressLine1'] = addressLine1;
    if (addressLine2 != null) body['addressLine2'] = addressLine2;
    if (landmark != null) body['landmark'] = landmark;
    if (city != null && city.isNotEmpty) body['city'] = city;
    if (state != null && state.isNotEmpty) body['state'] = state;
    if (pincode != null && pincode.isNotEmpty) {
      body['pinCode'] = pincode;
      body['pincode'] = pincode;
    }
    if (contactName != null && contactName.isNotEmpty) body['contactName'] = contactName;
    if (contactMobile != null && contactMobile.isNotEmpty) body['contactMobile'] = contactMobile;
    if (latitude != null && longitude != null) {
      body['latitude'] = latitude;
      body['longitude'] = longitude;
      body['location'] = {
        'type': 'Point',
        'coordinates': [longitude, latitude],
      };
    }
    if (isDefault != null) body['isDefault'] = isDefault;

    return await patch(ApiConstants.customerAddressDetail(targetId, addressId), body: body);
  }

  /// Delete saved delivery address
  static Future<dynamic> deleteAddress(String? customerId, String addressId) async {
    final targetId = _resolveCustomerId(customerId);
    if (targetId.isEmpty) {
      throw const ValidationFailure('Customer ID is required. Please ensure you are logged in.');
    }
    return await delete(ApiConstants.customerAddressDetail(targetId, addressId));
  }

  /// Get all saved delivery addresses for a customer (extracted from customer profile)
  static Future<List<Map<String, dynamic>>> getAddresses([String? customerId]) async {
    final targetId = _resolveCustomerId(customerId);
    if (targetId.isNotEmpty) {
      try {
        final profile = await getCustomerProfile(targetId);
        if (profile != null) {
          final cust = (profile['customer'] is Map ? profile['customer'] : profile) as Map<String, dynamic>;
          if (cust['addresses'] is List) {
            return (cust['addresses'] as List).whereType<Map<String, dynamic>>().toList();
          }
        }
      } catch (_) {}
    }

    final cached = _cachedCustomerProfile;
    if (cached != null) {
      final cust = (cached['customer'] is Map ? cached['customer'] : cached) as Map<String, dynamic>;
      if (cust['addresses'] is List) {
        return (cust['addresses'] as List).whereType<Map<String, dynamic>>().toList();
      }
    }
    return [];
  }

  /// Add family patient profile for prescription attachment
  static Future<dynamic> addFamilyMember(
    String? customerId, {
    required String fullName,
    String? relation,
    String? relationship,
    String? gender,
    String? dateOfBirth,
    int? age,
  }) async {
    final targetId = _resolveCustomerId(customerId);
    if (targetId.isEmpty) return null;

    final rawRel = (relation ?? relationship ?? 'OTHER').trim().toUpperCase();
    final validRel = switch (rawRel) {
      'SELF' => 'SELF',
      'SPOUSE' => 'SPOUSE',
      'FATHER' => 'FATHER',
      'MOTHER' => 'MOTHER',
      'SON' => 'SON',
      'DAUGHTER' => 'DAUGHTER',
      _ => 'OTHER',
    };

    final rawGen = (gender ?? 'OTHER').trim().toUpperCase();
    final validGen = switch (rawGen) {
      'MALE' || 'M' => 'MALE',
      'FEMALE' || 'F' => 'FEMALE',
      'PREFER_NOT_TO_SAY' => 'PREFER_NOT_TO_SAY',
      _ => 'OTHER',
    };

    String dob = dateOfBirth ?? '';
    if (dob.isEmpty) {
      final yearsAgo = age ?? 30;
      final calcDate = DateTime.now().subtract(Duration(days: 365 * yearsAgo));
      dob = calcDate.toUtc().toIso8601String();
    } else {
      try {
        final parsed = DateTime.parse(dob);
        dob = parsed.toUtc().toIso8601String();
      } catch (_) {}
    }

    final body = {
      'fullName': fullName,
      'relation': validRel,
      'gender': validGen,
      'dateOfBirth': dob,
    };
    return await post(ApiConstants.customerFamilyMembers(targetId), body: body);
  }

  /// Update an existing family patient profile
  static Future<dynamic> updateFamilyMember(
    String? customerId, {
    required String memberId,
    String? fullName,
    String? relation,
    String? gender,
    String? dateOfBirth,
    bool? isDefault,
  }) async {
    final targetId = _resolveCustomerId(customerId);
    if (targetId.isEmpty || memberId.isEmpty) return null;

    final body = <String, dynamic>{};
    if (fullName != null && fullName.trim().isNotEmpty) {
      body['fullName'] = fullName.trim();
    }
    if (relation != null) {
      final rawRel = relation.trim().toUpperCase();
      body['relation'] = switch (rawRel) {
        'SELF' => 'SELF',
        'SPOUSE' => 'SPOUSE',
        'FATHER' => 'FATHER',
        'MOTHER' => 'MOTHER',
        'SON' => 'SON',
        'DAUGHTER' => 'DAUGHTER',
        _ => 'OTHER',
      };
    }
    if (gender != null) {
      final rawGen = gender.trim().toUpperCase();
      body['gender'] = switch (rawGen) {
        'MALE' || 'M' => 'MALE',
        'FEMALE' || 'F' => 'FEMALE',
        'PREFER_NOT_TO_SAY' || 'PREFER NOT TO SAY' => 'PREFER_NOT_TO_SAY',
        _ => 'OTHER',
      };
    }
    if (dateOfBirth != null && dateOfBirth.isNotEmpty) {
      try {
        body['dateOfBirth'] = DateTime.parse(dateOfBirth).toUtc().toIso8601String();
      } catch (_) {
        body['dateOfBirth'] = dateOfBirth;
      }
    }
    if (isDefault != null) {
      body['isDefault'] = isDefault;
    }

    if (body.isEmpty) return null;
    return await patch(
      ApiConstants.customerFamilyMemberDetail(targetId, memberId),
      body: body,
    );
  }

  // ── 4. Digital Prescriptions ──────────────────────────────────────────────

  /// Upload digital prescription (Image or PDF <= 5MB)
  static Future<Map<String, dynamic>?> uploadPrescription({
    String? customerId,
    required String patientName,
    int? patientAge,
    String? patientGender,
    String? doctorName,
    String? doctorRegNumber,
    required DateTime prescriptionDate,
    required String documentUrl,
    int? fileSize,
    String? mimeType,
  }) async {
    final targetId = _resolveCustomerId(customerId);
    final body = <String, dynamic>{
      'customerId': targetId,
      'patientName': patientName,
      'prescriptionDate': prescriptionDate.toUtc().toIso8601String(),
      'documentUrl': documentUrl,
    };
    if (patientAge != null) body['patientAge'] = patientAge;
    if (patientGender != null) body['patientGender'] = patientGender;
    if (doctorName != null) body['doctorName'] = doctorName;
    if (doctorRegNumber != null) body['doctorRegNumber'] = doctorRegNumber;
    if (fileSize != null) body['fileSize'] = fileSize;
    if (mimeType != null) body['mimeType'] = mimeType;

    final res = await post(ApiConstants.prescriptions, body: body);
    return res is Map<String, dynamic> ? res : null;
  }

  /// List customer prescriptions
  static Future<List<Map<String, dynamic>>> listPrescriptions({
    String? customerId,
    String? status,
    int page = 1,
    int limit = 20,
  }) async {
    final targetId = _resolveCustomerId(customerId);
    final params = <String, dynamic>{'page': page, 'limit': limit};
    if (targetId.isNotEmpty) params['customerId'] = targetId;
    if (status != null && status.isNotEmpty) params['status'] = status;
    final res = await get(ApiConstants.prescriptions, queryParameters: params);
    if (res is List) {
      return res.whereType<Map<String, dynamic>>().toList();
    }
    return [];
  }

  /// Get prescription details and approved medicine quotas
  static Future<Map<String, dynamic>?> getPrescriptionById(String prescriptionId) async {
    final res = await get(ApiConstants.prescriptionDetail(prescriptionId));
    return res is Map<String, dynamic> ? res : null;
  }

  /// Delete digital prescription by ID
  /// Endpoint: DELETE https://mdp-mvp.onrender.com/api/v1/prescriptions/:prescriptionId
  static Future<dynamic> deletePrescription(String prescriptionId) async {
    final cleanId = prescriptionId.trim();
    if (cleanId.isEmpty) return null;

    return await delete(ApiConstants.prescriptionDetail(cleanId));
  }

  // ── 5. Cart & Pre-Checkout (Module 5 - 11 Endpoints) ─────────────────────

  /// 1. Get active customer cart with live catalog reconciliation & summary
  static Future<Map<String, dynamic>?> getCart() async {
    try {
      final res = await get(ApiConstants.cart);
      return res is Map<String, dynamic> ? res : null;
    } catch (_) {
      return null;
    }
  }

  /// 2. Add item to active cart (medicineId: 24-char ObjectId, quantity: 1..50)
  static Future<dynamic> addCartItem(String medicineId, [int quantity = 1]) async {
    return await post(ApiConstants.cartItems, body: {
      'medicineId': medicineId,
      'quantity': quantity.clamp(1, 50),
    });
  }

  /// 3. Update quantity of existing cart line item (itemId: line item _id, quantity: 1..50)
  static Future<dynamic> updateCartItemQuantity(String itemId, int quantity) async {
    return await patch(ApiConstants.cartItem(itemId), body: {
      'quantity': quantity.clamp(1, 50),
    });
  }

  /// 4. Remove a line item from active cart by line item _id
  static Future<dynamic> removeCartItem(String itemId) async {
    return await delete(ApiConstants.cartItem(itemId));
  }

  /// 5. Clear entire cart (resets items, store allocation, coupons, and prescription)
  static Future<dynamic> clearCart() async {
    return await delete(ApiConstants.cart);
  }

  /// 6. Preview 4km blind store allocation with FEFO stock check
  static Future<Map<String, dynamic>?> allocateStore(String addressId) async {
    final res = await post(ApiConstants.cartAllocate, body: {
      'addressId': addressId,
    });
    return res is Map<String, dynamic> ? res : null;
  }

  /// 7. Attach verified (APPROVED) prescription to active cart
  static Future<dynamic> attachCartPrescription(String prescriptionId) async {
    return await post(ApiConstants.cartPrescription, body: {
      'prescriptionId': prescriptionId,
    });
  }

  /// 8. Remove attached prescription from active cart
  static Future<dynamic> removeCartPrescription() async {
    return await delete(ApiConstants.cartPrescription);
  }

  /// 9. Apply promotional coupon code (e.g. WELCOME50, SAVE10)
  static Future<dynamic> applyCoupon(String couponCode) async {
    return await post(ApiConstants.cartCoupon, body: {
      'couponCode': couponCode.trim().toUpperCase(),
    });
  }

  /// 10. Remove applied coupon code
  static Future<dynamic> removeCoupon() async {
    return await delete(ApiConstants.cartCoupon);
  }

  /// 11. Atomic checkout orchestration & 15-minute stock lock (transitions to LOCKED)
  static Future<dynamic> checkout({
    required String addressId,
    String? prescriptionId,
    String? couponCode,
  }) async {
    final body = <String, dynamic>{'addressId': addressId};
    if (prescriptionId != null && prescriptionId.isNotEmpty) {
      body['prescriptionId'] = prescriptionId;
    }
    if (couponCode != null && couponCode.isNotEmpty) {
      body['couponCode'] = couponCode.trim().toUpperCase();
    }
    return await post(ApiConstants.cartCheckout, body: body);
  }

  /// 12. Place Order (Convert Locked Cart into Order)
  /// Endpoint: POST /api/v1/orders
  /// Parameters:
  /// - [paymentMethod]: Must be 'ONLINE' or 'COD'
  /// - [customerNote]: Optional instructions (max 250 characters)
  /// - [cartId]: Optional 24-hex Mongo ID of cart
  static Future<dynamic> placeOrder({
    required String paymentMethod,
    String? customerNote,
    String? cartId,
  }) async {
    final body = <String, dynamic>{
      'paymentMethod': paymentMethod.toUpperCase(),
    };
    if (customerNote != null && customerNote.trim().isNotEmpty) {
      body['customerNote'] = customerNote.trim();
    }
    if (cartId != null && cartId.trim().isNotEmpty) {
      body['cartId'] = cartId.trim();
    }
    return await post(ApiConstants.orders, body: body);
  }

  /// 13. List Customer Orders (Order History)
  /// Endpoint: GET /api/v1/orders
  static Future<dynamic> getOrders({
    int page = 1,
    int limit = 20,
    String? status,
    String? search,
  }) async {
    final queryParams = <String, dynamic>{
      'page': page,
      'limit': limit,
    };
    if (status != null && status.isNotEmpty && status.toUpperCase() != 'ALL') {
      queryParams['status'] = status.toUpperCase();
    }
    if (search != null && search.trim().isNotEmpty) {
      queryParams['search'] = search.trim();
    }
    return await get(ApiConstants.orders, queryParameters: queryParams);
  }

  /// 14. Get Order Detail & Live Tracking
  /// Endpoint: GET /api/v1/orders/:orderId (supports Mongo _id or ORD-2026-0001 code)
  static Future<dynamic> getOrderDetails(String orderId) async {
    return await get(ApiConstants.orderDetail(orderId));
  }

  /// 15. Cancel Order (Customer Self-Service before packing)
  /// Endpoint: POST /api/v1/orders/:orderId/cancel
  static Future<dynamic> cancelOrder({
    required String orderId,
    required String reason,
    String? note,
  }) async {
    final body = <String, dynamic>{
      'reason': reason,
    };
    if (note != null && note.trim().isNotEmpty) {
      body['note'] = note.trim();
    }
    return await post(ApiConstants.cancelOrder(orderId), body: body);
  }

  /// 16. Reorder Past Order (Populate Cart from Order)
  /// Endpoint: POST /api/v1/orders/:orderId/reorder (supports Mongo _id or ORD-2026-0001 code)
  static Future<dynamic> reorderOrder({
    required String orderId,
    String mode = 'REPLACE',
    List<String>? selectedItemIds,
  }) async {
    final body = <String, dynamic>{
      'mode': mode,
    };
    if (selectedItemIds != null && selectedItemIds.isNotEmpty) {
      body['selectedItemIds'] = selectedItemIds;
    }
    return await post(ApiConstants.reorderOrder(orderId), body: body);
  }

  // ── 6. Customer Online Payments (PhonePe v2) ──────────────────────────────

  static final RegExp _idempotencyKeyRegex = RegExp(r'^[a-zA-Z0-9._:-]{8,128}$');
  static final Random _secureRandom = Random.secure();
  static const String defaultPaymentRedirectUrl = 'https://medplatform.in/payment-status';

  /// Generates a fresh RFC 4122 UUID v4 Idempotency-Key for one payment attempt.
  static String createPaymentAttemptKey() {
    final bytes = List<int>.generate(16, (_) => _secureRandom.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int b) => b.toRadixString(16).padLeft(2, '0');
    final h = bytes.map(hex).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20, 32)}';
  }

  /// Validates that [url] is an http(s) URL on localhost, 127.0.0.1, or (*. )medplatform.in.
  static bool isTrustedPaymentRedirectUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return false;
    }
    final host = uri.host.toLowerCase();
    return host == 'localhost' ||
        host == '127.0.0.1' ||
        host == 'medplatform.in' ||
        host.endsWith('.medplatform.in');
  }

  /// Resolves a whitelisted PhonePe redirect URL for web local/prod or mobile builds.
  static String resolvePaymentRedirectUrl({String? orderId}) {
    if (kIsWeb) {
      final base = Uri.base;
      if ((base.scheme == 'http' || base.scheme == 'https') &&
          isTrustedPaymentRedirectUrl(base.origin)) {
        return Uri(
          scheme: base.scheme,
          host: base.host,
          port: base.hasPort ? base.port : null,
          path: '/order-confirmation',
          queryParameters: {
            if (orderId != null && orderId.trim().isNotEmpty)
              'orderId': orderId.trim(),
          },
        ).toString();
      }
    }
    return defaultPaymentRedirectUrl;
  }

  /// 17. Initiate PhonePe Checkout Session
  /// Endpoint: POST /api/v1/payments/initiate
  /// Note: Never sends payment amounts; backend computes totalPayablePaise from Order.
  static Future<Map<String, dynamic>> initiatePayment({
    required String orderIdOrCode,
    required String idempotencyKey,
    String? redirectUrl,
  }) async {
    final cleanOrderId = orderIdOrCode.trim();
    if (cleanOrderId.isEmpty) {
      throw const ValidationFailure('Order ID is required to initiate payment.');
    }
    final cleanKey = idempotencyKey.trim();
    if (!_idempotencyKeyRegex.hasMatch(cleanKey)) {
      throw const ValidationFailure('Invalid Idempotency-Key format.');
    }
    final resolvedRedirect = (redirectUrl != null && redirectUrl.trim().isNotEmpty)
        ? redirectUrl.trim()
        : resolvePaymentRedirectUrl();
    if (!isTrustedPaymentRedirectUrl(resolvedRedirect)) {
      throw const ValidationFailure('Untrusted payment redirect URL.');
    }

    final res = await post(
      ApiConstants.initiatePayment,
      body: {
        'orderId': cleanOrderId,
        'redirectUrl': resolvedRedirect,
        'idempotencyKey': cleanKey,
      },
    );

    if (res is Map<String, dynamic>) {
      final data = res['data'];
      if (data is Map<String, dynamic>) return data;
      return res;
    }
    throw const NetworkFailure('Invalid payment initiation response from server.');
  }

  /// 18. Live Payment & Refund Status Sync
  /// Endpoint: GET /api/v1/payments/status/:orderId
  static Future<Map<String, dynamic>> getPaymentStatus(String orderIdOrCode) async {
    final cleanOrderId = orderIdOrCode.trim();
    if (cleanOrderId.isEmpty) {
      throw const ValidationFailure('Order ID is required to check payment status.');
    }
    final res = await get(ApiConstants.paymentStatus(cleanOrderId));
    if (res is Map<String, dynamic>) {
      final data = res['data'];
      if (data is Map<String, dynamic>) return data;
      return res;
    }
    throw const NetworkFailure('Invalid payment status response from server.');
  }
}
