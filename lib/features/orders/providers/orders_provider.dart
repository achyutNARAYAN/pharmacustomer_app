import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../../core/errors/failures.dart';
import '../../../core/providers/load_status.dart';
import '../../../core/services/api_service.dart';
import '../repositories/orders_repository.dart';

export '../models/order_model.dart';
export '../models/payment_models.dart';

class OrdersProvider extends ChangeNotifier {
  final OrdersRepository? _repository;
  final List<OrderModel> _orders = [];

  String? _userId;
  LoadStatus _status = LoadStatus.uninitialized;
  bool _isLoading = false;
  String? _errorMessage;
  bool _disposed = false;
  Future<void>? _inFlightSync;
  DateTime? _lastSyncedAt;
  static const Duration _staleDuration = Duration(minutes: 2);

  OrdersProvider([this._repository, List<OrderModel>? initial]) {
    if (initial != null) {
      _orders.addAll(initial);
      _status = LoadStatus.ready;
    }
  }

  List<OrderModel> get orders => List.unmodifiable(_orders);
  int get activeCount => _orders.where((o) => o.isActive).length;
  LoadStatus get status => _status;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void addOrder(OrderModel order) {
    _orders.removeWhere((o) => o.id == order.id || o.orderCode == order.orderCode);
    _orders.insert(0, order);
    final repo = _repository;
    final uid = _userId;
    if (repo != null && uid != null) {
      repo.schedulePersist(uid, _orders);
    }
    _safeNotify();
  }

  Future<void> init() async {
    final repo = _repository;
    final uid = _userId;
    if (repo == null || uid == null) {
      _status = LoadStatus.ready;
      _safeNotify();
      return;
    }

    _status = LoadStatus.hydrating;
    _safeNotify();

    // 1. Hydrate local cache only; remote orders are fetched lazily when Orders tab opens.
    try {
      final loaded = await repo.hydrate(uid);
      if (_disposed || _userId != uid || _lastSyncedAt != null) return;
      _orders.clear();
      _orders.addAll(loaded);
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      if (!_disposed && _userId == uid) {
        _status = LoadStatus.ready;
        _safeNotify();
      }
    }
  }

  Future<void> syncRemoteOrders({
    String? filterStatus,
    String? search,
    bool silent = false,
    bool force = false,
  }) {
    final repo = _repository;
    if (repo == null || ApiService.token == null) return Future.value();

    final isUnfiltered = filterStatus == null && (search == null || search.isEmpty);
    if (isUnfiltered &&
        !force &&
        _lastSyncedAt != null &&
        DateTime.now().difference(_lastSyncedAt!) < _staleDuration &&
        _orders.isNotEmpty) {
      return Future.value();
    }
    if (isUnfiltered && _inFlightSync != null) {
      return _inFlightSync!;
    }

    final future = _doSyncRemoteOrders(
      repo,
      filterStatus: filterStatus,
      search: search,
      silent: silent,
    );
    if (isUnfiltered) {
      _inFlightSync = future;
      future.whenComplete(() {
        if (identical(_inFlightSync, future)) {
          _inFlightSync = null;
        }
      });
    }
    return future;
  }

  Future<void> _doSyncRemoteOrders(
    OrdersRepository repo, {
    String? filterStatus,
    String? search,
    bool silent = false,
  }) async {
    if (!silent) {
      _isLoading = true;
      _errorMessage = null;
      _safeNotify();
    }

    try {
      final remoteOrders = await repo.fetchRemoteOrders(
        status: filterStatus,
        search: search,
      );
      if (filterStatus == null && (search == null || search.isEmpty)) {
        // Preserve any known deliveryOtp (e.g. from POST /orders) if GET /orders omits it
        final knownOtps = <String, String>{};
        for (final existing in _orders) {
          final otp = existing.deliveryOtp?.trim();
          if (otp != null && otp.isNotEmpty) {
            if (existing.id.isNotEmpty) knownOtps[existing.id] = otp;
            if (existing.orderCode.isNotEmpty) knownOtps[existing.orderCode] = otp;
          }
        }
        final merged = remoteOrders.map((o) {
          if (o.deliveryOtp != null && o.deliveryOtp!.trim().isNotEmpty) return o;
          final fallbackOtp = knownOtps[o.id] ?? knownOtps[o.orderCode];
          return fallbackOtp != null ? o.copyWith(deliveryOtp: fallbackOtp) : o;
        }).toList();

        _orders.clear();
        _orders.addAll(merged);
        _lastSyncedAt = DateTime.now();
        final uid = _userId;
        if (uid != null) {
          repo.schedulePersist(uid, _orders);
        }
      }
      _status = LoadStatus.ready;
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      if (!silent) {
        _isLoading = false;
        _safeNotify();
      } else {
        _safeNotify();
      }
    }
  }

  Future<void> fetchOrders({bool silent = false, bool force = false}) async {
    await syncRemoteOrders(silent: silent, force: force);
  }

  Future<OrderModel> placeOrder({
    required String paymentMethod,
    String? customerNote,
    String? cartId,
  }) async {
    final repo = _repository;
    if (repo == null) {
      throw Exception('OrdersRepository not initialized');
    }
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();

    try {
      final newOrder = await repo.placeOrder(
        paymentMethod: paymentMethod,
        customerNote: customerNote,
        cartId: cartId,
      );
      addOrder(newOrder);
      return newOrder;
    } catch (e) {
      _errorMessage = e.toString();
      rethrow;
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  Future<OrderModel?> getOrderDetails(String orderId) async {
    final repo = _repository;
    if (repo == null) return null;
    try {
      final updated = await repo.fetchOrderDetails(orderId);
      if (updated != null) {
        final idx = _orders.indexWhere((o) => o.id == updated.id || o.orderCode == updated.orderCode);
        if (idx != -1) {
          final existingOtp = _orders[idx].deliveryOtp?.trim();
          final resolved = (updated.deliveryOtp == null || updated.deliveryOtp!.trim().isEmpty) &&
                  existingOtp != null &&
                  existingOtp.isNotEmpty
              ? updated.copyWith(deliveryOtp: existingOtp)
              : updated;
          _orders[idx] = resolved;
          final uid = _userId;
          if (uid != null) {
            repo.schedulePersist(uid, _orders);
          }
          _safeNotify();
          return resolved;
        } else {
          _orders.insert(0, updated);
        }
        final uid = _userId;
        if (uid != null) {
          repo.schedulePersist(uid, _orders);
        }
        _safeNotify();
      }
      return updated;
    } catch (_) {
      return null;
    }
  }

  Future<bool> cancelOrder({
    required String orderId,
    required String reason,
    String? note,
  }) async {
    final repo = _repository;
    if (repo == null) return false;

    // 1. Instant Optimistic Local Update
    final idx = _orders.indexWhere((o) => o.id == orderId || o.orderCode == orderId);
    OrderModel? originalOrder;
    if (idx != -1) {
      originalOrder = _orders[idx];
      _orders[idx] = originalOrder.copyWith(
        status: OrderStatus.CANCELLED,
        cancellationReason: reason,
        cancelledAt: DateTime.now(),
      );
      final uid = _userId;
      if (uid != null) {
        repo.schedulePersist(uid, _orders);
      }
      _safeNotify();
    }

    try {
      final effectiveId = (originalOrder != null && originalOrder.id.isNotEmpty)
          ? originalOrder.id
          : orderId;

      final success = await repo.cancelOrder(
        orderId: effectiveId,
        reason: reason,
        note: note,
      );

      // 2. Refresh authoritative list from server silently
      await syncRemoteOrders(silent: true);
      return success;
    } catch (e) {
      // Revert optimistic update on failure
      if (idx != -1 && originalOrder != null) {
        _orders[idx] = originalOrder;
        final uid = _userId;
        if (uid != null) {
          repo.schedulePersist(uid, _orders);
        }
      }
      _errorMessage = e.toString();
      _safeNotify();
      rethrow;
    }
  }

  Future<Map<String, dynamic>> reorderOrder({
    required String orderId,
    String mode = 'REPLACE',
    List<String>? selectedItemIds,
  }) async {
    final repo = _repository;
    if (repo == null) {
      throw Exception('OrdersRepository not initialized');
    }
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();

    try {
      return await repo.reorderOrder(
        orderId: orderId,
        mode: mode,
        selectedItemIds: selectedItemIds,
      );
    } catch (e) {
      _errorMessage = e.toString();
      rethrow;
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  // ── PhonePe v2 Payments & Live Status Sync ────────────────────────────────

  Future<PaymentInitiateResult> initiatePayment({
    required String orderIdOrCode,
    required String idempotencyKey,
    String? redirectUrl,
  }) async {
    final repo = _repository;
    if (repo == null) {
      final res = await ApiService.initiatePayment(
        orderIdOrCode: orderIdOrCode,
        idempotencyKey: idempotencyKey,
        redirectUrl: redirectUrl,
      );
      return PaymentInitiateResult.fromJson(res);
    }
    return repo.initiatePayment(
      orderIdOrCode: orderIdOrCode,
      idempotencyKey: idempotencyKey,
      redirectUrl: redirectUrl,
    );
  }

  /// Polls GET /api/v1/payments/status/:orderId and merges live payment/refund state into cached orders.
  Future<PaymentStatusResult?> refreshPaymentStatus(
    String orderIdOrCode, {
    bool syncOrderDetailsOnPaid = false,
    bool rethrowAuthFailure = false,
  }) async {
    final repo = _repository;
    try {
      final result = repo != null
          ? await repo.fetchPaymentStatus(orderIdOrCode)
          : PaymentStatusResult.fromJson(await ApiService.getPaymentStatus(orderIdOrCode));

      final idx = _orders.indexWhere(
        (o) =>
            (result.orderId.isNotEmpty && o.id == result.orderId) ||
            (result.orderCode.isNotEmpty && o.orderCode == result.orderCode) ||
            o.id == orderIdOrCode ||
            o.orderCode == orderIdOrCode,
      );

      if (idx != -1) {
        final existing = _orders[idx];
        final resolvedStatus = result.orderStatus.isNotEmpty
            ? OrderStatus.fromString(result.orderStatus)
            : existing.status;
        final updated = existing.copyWith(
          status: resolvedStatus,
          paymentStatus:
              result.paymentStatus.isNotEmpty ? result.paymentStatus : existing.paymentStatus,
          merchantTransactionId:
              result.merchantTransactionId ?? existing.merchantTransactionId,
          transactionStatus: result.transactionStatus.isNotEmpty
              ? result.transactionStatus
              : existing.transactionStatus,
          merchantRefundId: result.refund?.merchantRefundId ?? existing.merchantRefundId,
          refundAmountPaise: result.refund?.amountPaise ?? existing.refundAmountPaise,
        );
        _orders[idx] = updated;
        final uid = _userId;
        if (repo != null && uid != null) {
          repo.schedulePersist(uid, _orders);
        }
        _safeNotify();
      }

      if (syncOrderDetailsOnPaid && result.isCompleted) {
        final lookupId = result.orderId.isNotEmpty ? result.orderId : orderIdOrCode;
        await getOrderDetails(lookupId);
      }

      return result;
    } on AuthFailure {
      if (rethrowAuthFailure) rethrow;
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> getSavedPaymentAttemptKey(String orderKey) async {
    final repo = _repository;
    if (repo == null) return null;
    return repo.getSavedPaymentAttemptKey(_userId, orderKey);
  }

  Future<void> savePaymentAttemptKey(String orderKey, String idempotencyKey) async {
    final repo = _repository;
    if (repo == null) return;
    await repo.savePaymentAttemptKey(_userId, orderKey, idempotencyKey);
  }

  Future<void> clearPaymentAttemptKey(List<String> orderKeys) async {
    final repo = _repository;
    if (repo == null) return;
    await repo.clearPaymentAttemptKey(_userId, orderKeys);
  }

  void bindUser(String? userId) {
    if (_userId == userId) return;
    _userId = userId;

    scheduleMicrotask(() async {
      if (_disposed) return;
      await init();
    });
  }

  Future<void> refresh() async {
    await syncRemoteOrders(force: true);
  }

  Future<void> clearAll() async {
    _orders.clear();
    final repo = _repository;
    final uid = _userId;
    if (repo != null && uid != null) {
      await repo.clearOrders(uid);
    }
    _safeNotify();
  }

  void reset() {
    _orders.clear();
    _status = LoadStatus.ready;
    _safeNotify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
