import 'package:flutter/foundation.dart';

/// Response payload from POST /api/v1/payments/initiate.
@immutable
class PaymentInitiateResult {
  final String paymentId;
  final String merchantTransactionId;
  final String orderId;
  final String orderCode;
  final String paymentUrl;
  final int amountPaise;
  final String currency;
  final String status;

  const PaymentInitiateResult({
    required this.paymentId,
    required this.merchantTransactionId,
    required this.orderId,
    required this.orderCode,
    required this.paymentUrl,
    required this.amountPaise,
    this.currency = 'INR',
    this.status = 'INITIATED',
  });

  factory PaymentInitiateResult.fromJson(Map<String, dynamic> raw) {
    final json = raw['data'] is Map<String, dynamic>
        ? raw['data'] as Map<String, dynamic>
        : raw;
    return PaymentInitiateResult(
      paymentId: json['paymentId']?.toString() ?? '',
      merchantTransactionId: json['merchantTransactionId']?.toString() ?? '',
      orderId: json['orderId']?.toString() ?? '',
      orderCode: json['orderCode']?.toString() ?? '',
      paymentUrl: json['paymentUrl']?.toString().trim() ?? '',
      amountPaise: (json['amountPaise'] as num?)?.toInt() ?? 0,
      currency: json['currency']?.toString() ?? 'INR',
      status: (json['status']?.toString() ?? 'INITIATED').toUpperCase(),
    );
  }
}

/// Payment instrument metadata returned by GET /api/v1/payments/status/:orderId.
@immutable
class PaymentInstrument {
  final String? type;
  final String? utr;
  final String? vpa;
  final String? cardNetwork;
  final String? cardLast4;
  final String? bankTransactionId;
  final String? pgServiceTransactionId;

  const PaymentInstrument({
    this.type,
    this.utr,
    this.vpa,
    this.cardNetwork,
    this.cardLast4,
    this.bankTransactionId,
    this.pgServiceTransactionId,
  });

  factory PaymentInstrument.fromJson(Map<String, dynamic> json) {
    return PaymentInstrument(
      type: json['type']?.toString(),
      utr: json['utr']?.toString(),
      vpa: json['vpa']?.toString(),
      cardNetwork: json['cardNetwork']?.toString(),
      cardLast4: json['cardLast4']?.toString(),
      bankTransactionId: json['bankTransactionId']?.toString(),
      pgServiceTransactionId: json['pgServiceTransactionId']?.toString(),
    );
  }

  String? get displayLabel {
    final cleanType = type?.trim();
    if (cleanType == null || cleanType.isEmpty) return null;
    if (vpa != null && vpa!.trim().isNotEmpty) {
      return '$cleanType • ${vpa!.trim()}';
    }
    if (cardNetwork != null && cardLast4 != null && cardLast4!.trim().isNotEmpty) {
      return '${cardNetwork!.trim()} •••• ${cardLast4!.trim()}';
    }
    return cleanType;
  }
}

/// Refund metadata returned by GET /api/v1/payments/status/:orderId.
@immutable
class PaymentRefundInfo {
  final String? merchantRefundId;
  final int? amountPaise;
  final String? status;

  const PaymentRefundInfo({
    this.merchantRefundId,
    this.amountPaise,
    this.status,
  });

  factory PaymentRefundInfo.fromJson(Map<String, dynamic> json) {
    return PaymentRefundInfo(
      merchantRefundId: json['merchantRefundId']?.toString(),
      amountPaise: (json['amountPaise'] as num?)?.toInt(),
      status: json['status']?.toString().toUpperCase(),
    );
  }
}

/// Live payment & refund status returned by GET /api/v1/payments/status/:orderId.
@immutable
class PaymentStatusResult {
  final String orderId;
  final String orderCode;
  final String orderStatus;
  final String paymentStatus;
  final String transactionStatus;
  final String? merchantTransactionId;
  final int amountPaise;
  final PaymentInstrument? instrument;
  final PaymentRefundInfo? refund;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const PaymentStatusResult({
    required this.orderId,
    required this.orderCode,
    required this.orderStatus,
    required this.paymentStatus,
    required this.transactionStatus,
    this.merchantTransactionId,
    required this.amountPaise,
    this.instrument,
    this.refund,
    this.createdAt,
    this.updatedAt,
  });

  factory PaymentStatusResult.fromJson(Map<String, dynamic> raw) {
    final json = raw['data'] is Map<String, dynamic>
        ? raw['data'] as Map<String, dynamic>
        : raw;
    return PaymentStatusResult(
      orderId: json['orderId']?.toString() ?? '',
      orderCode: json['orderCode']?.toString() ?? '',
      orderStatus: (json['orderStatus']?.toString() ?? '').toUpperCase().trim(),
      paymentStatus: (json['paymentStatus']?.toString() ?? '').toUpperCase().trim(),
      transactionStatus:
          (json['transactionStatus']?.toString() ?? '').toUpperCase().trim(),
      merchantTransactionId: json['merchantTransactionId']?.toString(),
      amountPaise: (json['amountPaise'] as num?)?.toInt() ?? 0,
      instrument: json['instrument'] is Map<String, dynamic>
          ? PaymentInstrument.fromJson(json['instrument'] as Map<String, dynamic>)
          : null,
      refund: json['refund'] is Map<String, dynamic>
          ? PaymentRefundInfo.fromJson(json['refund'] as Map<String, dynamic>)
          : null,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString())
          : null,
    );
  }

  /// Active online payment still awaiting PhonePe confirmation.
  bool get isPending =>
      transactionStatus == 'INITIATED' ||
      transactionStatus == 'PENDING' ||
      transactionStatus == 'UNKNOWN';

  /// Only consider order paid when both transactionStatus and paymentStatus agree.
  bool get isCompleted =>
      transactionStatus == 'COMPLETED' && paymentStatus == 'PAID';

  bool get isFailed => const {
        'FAILED',
        'CANCELLED',
        'CANCELED',
        'EXPIRED',
        'DECLINED',
      }.contains(transactionStatus);

  bool get isRefundPending =>
      transactionStatus == 'REFUND_PENDING' || paymentStatus == 'REFUND_PENDING';

  bool get isRefunded =>
      transactionStatus == 'REFUNDED' ||
      paymentStatus == 'REFUNDED' ||
      orderStatus == 'REFUNDED';

  bool get isRefundFailed =>
      transactionStatus == 'REFUND_FAILED' || paymentStatus == 'REFUND_FAILED';

  int get effectiveRefundAmountPaise => refund?.amountPaise ?? amountPaise;

  String get formattedAmount => _formatPaise(amountPaise);

  String get formattedRefundAmount => _formatPaise(effectiveRefundAmountPaise);

  static String _formatPaise(int paise) {
    final rupees = paise / 100.0;
    return '₹${paise % 100 == 0 ? rupees.toStringAsFixed(0) : rupees.toStringAsFixed(2)}';
  }
}
