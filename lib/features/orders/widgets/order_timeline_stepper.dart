import 'package:flutter/material.dart';
import '../../../core/theme.dart';
import '../models/order_model.dart';

/// Interactive Order Timeline Stepper based on MDP State Machine Doc Section 2
class OrderTimelineStepper extends StatelessWidget {
  final OrderStatus status;
  final List<OrderStatusHistory> statusHistory;
  final bool isCompact;
  final String? rejectionReason;
  final String? cancellationReason;
  final String? paymentStatus;
  final String? merchantRefundId;
  final int? refundAmountPaise;

  const OrderTimelineStepper({
    super.key,
    required this.status,
    this.statusHistory = const [],
    this.isCompact = false,
    this.rejectionReason,
    this.cancellationReason,
    this.paymentStatus,
    this.merchantRefundId,
    this.refundAmountPaise,
  });

  static const List<Map<String, dynamic>> _steps = [
    {
      'step': 1,
      'status': OrderStatus.ORDER_PLACED,
      'title': 'Order Confirmed',
      'subtitle': 'Your order was sent to the pharmacy',
      'icon': Icons.receipt_long_rounded,
    },
    {
      'step': 2,
      'status': OrderStatus.STORE_ACCEPTED,
      'title': 'Pharmacy Accepted',
      'subtitle': 'The pharmacy is checking item availability',
      'icon': Icons.storefront_rounded,
    },
    {
      'step': 3,
      'status': OrderStatus.PACKING,
      'title': 'Packing Medicines',
      'subtitle': 'Chemist is picking batches & sealing package',
      'icon': Icons.inventory_2_rounded,
    },
    {
      'step': 4,
      'status': OrderStatus.READY_FOR_PICKUP,
      'title': 'Ready for Pickup',
      'subtitle': 'Package sealed, waiting for delivery partner',
      'icon': Icons.shopping_bag_outlined,
    },
    {
      'step': 5,
      'status': OrderStatus.DRIVER_ASSIGNED,
      'title': 'Rider Assigned',
      'subtitle': 'Delivery partner heading to pharmacy',
      'icon': Icons.person_pin_circle_rounded,
    },
    {
      'step': 6,
      'status': OrderStatus.OUT_FOR_DELIVERY,
      'title': 'Out for Delivery',
      'subtitle': 'Rider on the way with your package',
      'icon': Icons.moped_rounded,
    },
    {
      'step': 7,
      'status': OrderStatus.DELIVERED,
      'title': 'Delivered 🎉',
      'subtitle': 'Handover completed successfully',
      'icon': Icons.check_circle_rounded,
    },
  ];

  DateTime? _findTimeForStatus(OrderStatus target) {
    try {
      final entry = statusHistory.firstWhere(
        (h) => h.status == target,
      );
      return entry.changedAt;
    } catch (_) {
      return null;
    }
  }

  String _formatTime(DateTime? dt) {
    if (dt == null) return '';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    if (isCompact) {
      return _buildCompactStepper();
    }
    return _buildFullStepper();
  }

  /// Compact 4-stage Horizontal Stepper matching the Orders card design.
  Widget _buildCompactStepper() {
    final currentStep = status.timelineStep;
    final isTerminal = status.isTerminal;

    if (isTerminal) {
      return _buildTerminalBanner();
    }
    if (status == OrderStatus.PAYMENT_PENDING) {
      return _buildPaymentPendingBanner();
    }

    // Collapse the 7-step backend state machine into 4 clear customer stages:
    // 0: Order Placed (step >= 1)
    // 1: Preparing Order (STORE_ACCEPTED / PACKING / READY_FOR_PICKUP -> step >= 2)
    // 2: Out for Delivery (DRIVER_ASSIGNED / OUT_FOR_DELIVERY -> step >= 5)
    // 3: Delivered (step >= 7)
    final activeStage = currentStep >= 7
        ? 3
        : (currentStep >= 5
            ? 2
            : (currentStep >= 2 ? 1 : 0));

    const stages = [
      (label: 'Order\nPlaced', icon: Icons.check_rounded),
      (label: 'Preparing\nOrder', icon: Icons.inventory_2_rounded),
      (label: 'Out for\nDelivery', icon: Icons.moped_rounded),
      (label: 'Delivered', icon: Icons.check_rounded),
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: List.generate(stages.length * 2 - 1, (idx) {
              if (idx.isOdd) {
                final leftStage = idx ~/ 2;
                final segmentDone = activeStage > leftStage;
                return Expanded(
                  child: Container(
                    height: 2.5,
                    color: segmentDone
                        ? AppTheme.primary
                        : const Color(0xFFD9E4EA),
                  ),
                );
              }
              final stageIndex = idx ~/ 2;
              final isCompleted =
                  activeStage > stageIndex || (activeStage == 3 && stageIndex == 3);
              final isCurrent = activeStage == stageIndex && activeStage < 3;
              final isReached = isCompleted || isCurrent;

              return Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isReached
                      ? AppTheme.primary
                      : const Color(0xFFCBD5E1),
                  boxShadow: isCurrent
                      ? [
                          BoxShadow(
                            color: AppTheme.primary.withValues(alpha: 0.25),
                            blurRadius: 0,
                            spreadRadius: 3.5,
                          ),
                        ]
                      : null,
                ),
                child: Icon(
                  isCurrent ? stages[stageIndex].icon : Icons.check_rounded,
                  size: isCurrent ? 13 : 14,
                  color: Colors.white,
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: List.generate(stages.length, (stageIndex) {
            final isReached = activeStage >= stageIndex;
            final isCurrent = activeStage == stageIndex;
            return Expanded(
              child: Text(
                stages[stageIndex].label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.2,
                  fontWeight: isCurrent
                      ? FontWeight.w700
                      : (isReached ? FontWeight.w600 : FontWeight.w500),
                  color: isReached ? AppTheme.text : AppTheme.mutedText,
                ),
              ),
            );
          }),
        ),
      ],
    );
  }

  /// Full Detailed Vertical Stepper
  Widget _buildFullStepper() {
    final currentStep = status.timelineStep;
    final isTerminal = status.isTerminal;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isTerminal) ...[
          _buildTerminalBanner(),
          const SizedBox(height: 16),
        ] else if (status == OrderStatus.PAYMENT_PENDING) ...[
          _buildPaymentPendingBanner(),
          const SizedBox(height: 16),
        ],

        // Stepper Title
        Row(
          children: [
            const Icon(Icons.timeline_rounded, color: AppTheme.subsidyTeal, size: 20),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Live Order Timeline',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.text,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isTerminal
                      ? Colors.red.shade50
                      : AppTheme.subsidyTeal.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isTerminal
                        ? Colors.red.shade200
                        : AppTheme.subsidyTeal.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  status.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isTerminal ? Colors.red.shade700 : AppTheme.primaryDark,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Steps List
        ...List.generate(_steps.length, (index) {
          final item = _steps[index];
          final stepNum = item['step'] as int;
          final stepStatus = item['status'] as OrderStatus;
          final title = item['title'] as String;
          final subtitle = item['subtitle'] as String;
          final isLast = index == _steps.length - 1;

          final isDone = !isTerminal && currentStep > stepNum;
          final isCurrent = !isTerminal && currentStep == stepNum;

          final time = _findTimeForStatus(stepStatus);

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Indicator Line & Icon
              Column(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDone
                          ? AppTheme.subsidyTeal
                          : (isCurrent
                              ? const Color(0xFFCCFBF1)
                              : const Color(0xFFF0FDFA)),
                      border: Border.all(
                        color: isDone
                            ? AppTheme.subsidyTeal
                            : (isCurrent
                                ? AppTheme.subsidyTeal
                                : const Color(0xFF99F6E4)),
                        width: isCurrent ? 2.5 : 1.5,
                      ),
                    ),
                    child: Center(
                      child: isDone
                          ? const Icon(Icons.check, size: 16, color: Colors.white)
                          : isCurrent
                              ? Container(
                                  width: 10,
                                  height: 10,
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: AppTheme.subsidyTeal,
                                  ),
                                )
                              : Text(
                                  '$stepNum',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.subsidyTeal.withValues(alpha: 0.65),
                                  ),
                                ),
                    ),
                  ),
                  if (!isLast)
                    Container(
                      width: 2,
                      height: 38,
                      color: isDone
                          ? AppTheme.subsidyTeal
                          : AppTheme.subsidyTeal.withValues(alpha: 0.22),
                    ),
                ],
              ),
              const SizedBox(width: 14),

              // Step Details Text
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: isCurrent
                                    ? FontWeight.bold
                                    : (isDone ? FontWeight.w600 : FontWeight.normal),
                                color: isCurrent
                                    ? AppTheme.primaryDark
                                    : (isDone ? AppTheme.text : AppTheme.mutedText),
                              ),
                            ),
                          ),
                          if (time != null)
                            Text(
                              _formatTime(time),
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.mutedText,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.3,
                          color: isCurrent
                              ? AppTheme.textSecondary
                              : (isDone ? AppTheme.mutedText : Colors.grey.shade400),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        }),
      ],
    );
  }

  Widget _buildPaymentPendingBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.warningBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.warningText.withValues(alpha: 0.35)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.hourglass_top_rounded, color: AppTheme.warningText, size: 22),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Payment Pending',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Color(0xFFB45309),
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Complete or verify your online payment so the pharmacy can accept your order.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.3,
                    color: Color(0xFF92400E),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Terminal State Alert Banner (Cancelled, Rejected, Failed, Refunded)
  Widget _buildTerminalBanner() {
    final normalizedPayStatus = paymentStatus?.toUpperCase().trim();
    if (normalizedPayStatus == 'REFUND_PENDING') {
      return _bannerCard(
        color: AppTheme.warningText,
        icon: Icons.currency_rupee_rounded,
        title: 'Refund in Progress',
        message: 'Your refund is being processed by PhonePe. Refresh status to track settlement.',
      );
    }
    if (normalizedPayStatus == 'REFUND_FAILED') {
      return _bannerCard(
        color: Colors.red,
        icon: Icons.support_agent_rounded,
        title: 'Refund Issue — Contact Support',
        message: 'We could not complete the refund automatically. Please contact support for help.',
      );
    }
    if (normalizedPayStatus == 'REFUNDED' || status == OrderStatus.REFUNDED) {
      final amountText = refundAmountPaise != null && refundAmountPaise! > 0
          ? '₹${(refundAmountPaise! / 100).toStringAsFixed(refundAmountPaise! % 100 == 0 ? 0 : 2)} '
          : 'Full order amount ';
      final refText = (merchantRefundId != null && merchantRefundId!.isNotEmpty)
          ? ' (Ref: $merchantRefundId)'
          : '';
      return _bannerCard(
        color: const Color(0xFF16A34A),
        icon: Icons.currency_rupee_rounded,
        title: 'Refund Completed',
        message: '${amountText}has been refunded to your original payment method$refText.',
      );
    }

    final (color, icon, title, message) = switch (status) {
      OrderStatus.CANCELLED => (
          Colors.red,
          Icons.cancel_rounded,
          'Order Cancelled',
          cancellationReason != null && cancellationReason!.isNotEmpty
              ? cancellationReason!
              : 'This order has been cancelled by customer request.',
        ),
      OrderStatus.STORE_REJECTED => (
          Colors.amber.shade900,
          Icons.error_outline_rounded,
          'Pharmacy Unavailable',
          rejectionReason != null && rejectionReason!.isNotEmpty
              ? rejectionReason!
              : 'Pharmacy could not fulfill inventory. Auto-refund initiated.',
        ),
      OrderStatus.DELIVERY_FAILED => (
          Colors.red,
          Icons.wrong_location_rounded,
          'Delivery Failed',
          'Rider could not reach destination. Our support team will assist.',
        ),
      _ => (
          Colors.grey,
          Icons.info_outline_rounded,
          status.displayTitle,
          '',
        ),
    };

    return _bannerCard(color: color, icon: icon, title: title, message: message);
  }

  Widget _bannerCard({
    required Color color,
    required IconData icon,
    required String title,
    required String message,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: color,
                  ),
                ),
                if (message.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    message,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.3,
                      color: color.withValues(alpha: 0.9),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
