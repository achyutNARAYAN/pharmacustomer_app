import 'dart:convert';
import '../../../core/services/api_service.dart';
import '../../../core/storage/key_value_store.dart';
import '../models/order_model.dart';
import '../models/payment_models.dart';

export '../models/order_model.dart';
export '../models/payment_models.dart';

class OrdersRepository {
  final KeyValueStore store;

  OrdersRepository({
    required this.store,
  });

  String keyFor(String userId) => 'orders.$userId';

  /// 1. Hydrate cached orders from local device storage
  Future<List<OrderModel>> hydrate(String userId) async {
    try {
      final key = keyFor(userId);
      final raw = await store.read(key);
      if (raw == null || raw.isEmpty) return [];

      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return [];

      final data = decoded.containsKey('data') && decoded['data'] is Map<String, dynamic>
          ? decoded['data'] as Map<String, dynamic>
          : decoded;

      final rawList = data['orders'];
      if (rawList is! List) return [];

      final orders = <OrderModel>[];
      for (final item in rawList) {
        if (item is Map<String, dynamic>) {
          try {
            orders.add(OrderModel.fromJson(item));
          } catch (_) {}
        }
      }
      return orders;
    } catch (_) {
      return [];
    }
  }

  /// 2. Persist orders to local disk
  void schedulePersist(String userId, List<OrderModel> orders) {
    final key = keyFor(userId);
    store.write(
      key,
      jsonEncode({
        'orders': orders.take(20).map((o) => o.toJson()).toList(),
      }),
    );
  }

  /// 3. Fetch remote orders from production API (GET /api/v1/orders)
  Future<List<OrderModel>> fetchRemoteOrders({
    int page = 1,
    int limit = 20,
    String? status,
    String? search,
  }) async {
    try {
      final res = await ApiService.getOrders(
        page: page,
        limit: limit,
        status: status,
        search: search,
      );

      final List<dynamic> list;
      if (res is List) {
        list = res;
      } else if (res is Map<String, dynamic> && res['data'] is List) {
        list = res['data'] as List;
      } else {
        return [];
      }

      final orders = <OrderModel>[];
      for (final item in list) {
        if (item is Map<String, dynamic>) {
          try {
            orders.add(OrderModel.fromJson(item));
          } catch (_) {}
        }
      }
      return orders;
    } catch (e) {
      rethrow;
    }
  }

  /// 4. Fetch specific order details (GET /api/v1/orders/:orderId)
  Future<OrderModel?> fetchOrderDetails(String orderId) async {
    try {
      final res = await ApiService.getOrderDetails(orderId);
      if (res is Map<String, dynamic>) {
        final rawData = res.containsKey('data') && res['data'] is Map<String, dynamic>
            ? res['data'] as Map<String, dynamic>
            : res;
        final data = rawData['order'] is Map<String, dynamic>
            ? <String, dynamic>{
                ...rawData,
                ...(rawData['order'] as Map<String, dynamic>),
              }
            : rawData;
        return OrderModel.fromJson(data);
      }
      return null;
    } catch (e) {
      rethrow;
    }
  }

  /// 5. Place real order (POST /api/v1/orders)
  Future<OrderModel> placeOrder({
    required String paymentMethod,
    String? customerNote,
    String? cartId,
  }) async {
    final res = await ApiService.placeOrder(
      paymentMethod: paymentMethod,
      customerNote: customerNote,
      cartId: cartId,
    );
    if (res is Map<String, dynamic>) {
      final data = res.containsKey('data') && res['data'] is Map<String, dynamic>
          ? res['data'] as Map<String, dynamic>
          : res;
      return OrderModel.fromJson(data);
    }
    throw Exception('Invalid order response from server');
  }

  /// 6. Cancel order (POST /api/v1/orders/:orderId/cancel)
  Future<bool> cancelOrder({
    required String orderId,
    required String reason,
    String? note,
  }) async {
    final res = await ApiService.cancelOrder(
      orderId: orderId,
      reason: reason,
      note: note,
    );
    return res != null;
  }

  /// 7. Reorder past order (POST /api/v1/orders/:orderId/reorder)
  Future<Map<String, dynamic>> reorderOrder({
    required String orderId,
    String mode = 'REPLACE',
    List<String>? selectedItemIds,
  }) async {
    final res = await ApiService.reorderOrder(
      orderId: orderId,
      mode: mode,
      selectedItemIds: selectedItemIds,
    );
    if (res is Map<String, dynamic>) {
      return res;
    }
    return <String, dynamic>{};
  }

  Future<void> clearOrders(String userId) async {
    await store.remove(keyFor(userId));
  }

  Future<void> wipeUser(String userId) async {
    await store.remove(keyFor(userId));
    await store.remove(_paymentAttemptsKeyFor(userId));
  }

  // ── PhonePe v2 Payments & Idempotency Persistence ─────────────────────────

  String _paymentAttemptsKeyFor(String userId) => 'payment_attempts.$userId';

  Future<PaymentInitiateResult> initiatePayment({
    required String orderIdOrCode,
    required String idempotencyKey,
    String? redirectUrl,
  }) async {
    final res = await ApiService.initiatePayment(
      orderIdOrCode: orderIdOrCode,
      idempotencyKey: idempotencyKey,
      redirectUrl: redirectUrl,
    );
    return PaymentInitiateResult.fromJson(res);
  }

  Future<PaymentStatusResult> fetchPaymentStatus(String orderIdOrCode) async {
    final res = await ApiService.getPaymentStatus(orderIdOrCode);
    return PaymentStatusResult.fromJson(res);
  }

  Future<Map<String, String>> _readPaymentAttempts(String? userId) async {
    if (userId == null || userId.isEmpty) return {};
    try {
      final raw = await store.read(_paymentAttemptsKeyFor(userId));
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
    } catch (_) {}
    return {};
  }

  Future<String?> getSavedPaymentAttemptKey(String? userId, String orderKey) async {
    if (userId == null || userId.isEmpty || orderKey.trim().isEmpty) return null;
    final map = await _readPaymentAttempts(userId);
    return map[orderKey.trim()];
  }

  Future<void> savePaymentAttemptKey(
    String? userId,
    String orderKey,
    String idempotencyKey,
  ) async {
    if (userId == null || userId.isEmpty || orderKey.trim().isEmpty || idempotencyKey.trim().isEmpty) return;
    final map = await _readPaymentAttempts(userId);
    map[orderKey.trim()] = idempotencyKey.trim();
    await store.write(_paymentAttemptsKeyFor(userId), jsonEncode(map));
  }

  Future<void> clearPaymentAttemptKey(String? userId, List<String> orderKeys) async {
    if (userId == null || userId.isEmpty) return;
    final cleanKeys = orderKeys.map((k) => k.trim()).where((k) => k.isNotEmpty).toList();
    if (cleanKeys.isEmpty) return;
    final map = await _readPaymentAttempts(userId);
    var changed = false;
    for (final key in cleanKeys) {
      if (map.remove(key) != null) changed = true;
    }
    if (changed) {
      await store.write(_paymentAttemptsKeyFor(userId), jsonEncode(map));
    }
  }
}
