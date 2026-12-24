import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../cart/providers/cart_notifier.dart';
import '../../core/services/api_service.dart';
import '../cart/cart.dart';
import '../orders/providers/orders_provider.dart';
import '../../core/constants/app_assets.dart';
import '../../core/theme.dart';
import '../../core/widgets/atmospheric_background.dart';
import '../../core/widgets/circle_action_button.dart';
import '../../core/widgets/coming_soon_sheet.dart';
import '../../core/widgets/doctor_mascot.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/customer_support_sheet.dart';
import '../../core/widgets/priority_trust_banner.dart';
import '../home/search.dart';
import 'prescription_review.dart';
import 'prescription_upload_sheet.dart';
import 'providers/prescription_provider.dart';
import 'repositories/prescription_repository.dart';
import 'widgets/prescription_progress_step.dart';
import 'widgets/prescription_detail_sheet.dart';

class PrescriptionVault extends StatefulWidget {
  final String patientName;
  final String? patientId;
  final List<String> allergies;
  final VoidCallback? onBack;
  final bool isTabRoot;

  const PrescriptionVault({
    super.key,
    required this.patientName,
    this.patientId,
    this.allergies = const [],
    this.onBack,
    this.isTabRoot = false,
  });

  @override
  State<PrescriptionVault> createState() => _PrescriptionVaultState();
}

class _PrescriptionVaultState extends State<PrescriptionVault> {
  int _tab = 0;
  late bool _filterByPatient =
      widget.patientId != null &&
      widget.patientId!.trim().isNotEmpty &&
      widget.patientId != 'self';

  bool get _hasFamilyMemberScope =>
      widget.patientId != null &&
      widget.patientId!.trim().isNotEmpty &&
      widget.patientId != 'self';

  bool _matchesScopedPatient(Prescription p) {
    final targetId = widget.patientId?.trim();
    if (targetId != null &&
        targetId.isNotEmpty &&
        p.patientId != null &&
        p.patientId!.trim() == targetId) {
      return true;
    }
    final targetName = widget.patientName.trim().toLowerCase();
    final rxName = p.patientName?.trim().toLowerCase() ?? '';
    return targetName.isNotEmpty && rxName.isNotEmpty && targetName == rxName;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<PrescriptionProvider?>()?.ensureLoaded();
      }
    });
  }

  Future<void> _onRefresh() async {
    final rxProvider = context.read<PrescriptionProvider?>();
    if (rxProvider != null) {
      await rxProvider.refresh();
    }
  }

  void _handleBack() {
    if (widget.onBack != null) {
      widget.onBack!();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  String _formatDate(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final rxProvider = context.watch<PrescriptionProvider?>();
    final rawPrescriptions = rxProvider?.prescriptions ?? [];
    final allPrescriptions = (_hasFamilyMemberScope && _filterByPatient)
        ? rawPrescriptions.where(_matchesScopedPatient).toList()
        : rawPrescriptions;
    final activeList = allPrescriptions
        .where(
          (p) =>
              p.status == PrescriptionStatus.approved ||
              p.status == PrescriptionStatus.uploaded,
        )
        .toList();
    final underReviewList = allPrescriptions
        .where(
          (p) =>
              p.status == PrescriptionStatus.underReview ||
              p.status == PrescriptionStatus.queued ||
              p.status == PrescriptionStatus.uploading,
        )
        .toList();
    final archivedList = allPrescriptions
        .where(
          (p) =>
              p.status == PrescriptionStatus.expired ||
              p.status == PrescriptionStatus.rejected,
        )
        .toList();

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Stack(
        children: [
          const AtmosphericHeaderBackdrop(height: 220),
          SafeArea(
            bottom: false,
            child: AppTheme.constrainWidth(
              Column(
                children: [
                  _buildHeader(),
                if (_hasFamilyMemberScope)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppTheme.outlineBorder),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.people_outline_rounded,
                            size: 18,
                            color: AppTheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _filterByPatient
                                  ? 'Showing prescriptions for ${widget.patientName}'
                                  : 'Showing all account prescriptions',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.text,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => setState(
                              () => _filterByPatient = !_filterByPatient,
                            ),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            child: Text(
                              _filterByPatient
                                  ? 'Show all'
                                  : 'Only ${widget.patientName.split(' ').first}',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                _tabs(
                  activeCount: activeList.length,
                  reviewCount: underReviewList.length,
                  archivedCount: archivedList.length,
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _onRefresh,
                    color: AppTheme.primary,
                    child: _tab == 0
                        ? (activeList.isNotEmpty
                            ? _activeView(activeList)
                            : _emptyView())
                        : _tab == 1
                        ? _underReviewView(underReviewList)
                        : _archivedView(archivedList),
                  ),
                ),
              ],
            ),
          ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final isCompact = AppTheme.isCompactWidth(context);
    final hPad = AppTheme.horizontalPadding(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 6),
      child: Row(
        children: [
          if (!widget.isTabRoot) ...[
            CircleActionButton(
              icon: Icons.arrow_back_ios_new_rounded,
              tooltip: 'Back',
              size: 38,
              iconSize: 17,
              onTap: _handleBack,
            ),
            const SizedBox(width: 10),
          ],
          SizedBox(
            width: isCompact ? 38 : 44,
            height: isCompact ? 38 : 44,
            child: Image.asset(
              AppAssets.rxShieldDoc,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Icon(
                Icons.verified_user_rounded,
                color: AppTheme.primary,
                size: 34,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Prescription Vault',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: isCompact ? 18 : 20,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.text,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 2),
                GestureDetector(
                  onTap: _showInfo,
                  child: const Text(
                    'Your prescriptions, organized & secure',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.mutedText,
                      fontWeight: FontWeight.w500,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          CircleActionButton(
            icon: Icons.support_agent_rounded,
            tooltip: 'Pharmacist Support',
            backgroundColor: const Color(0xFFE3F5F8),
            iconColor: AppTheme.primaryDark,
            onTap: () => showCustomerSupportSheet(
              context,
              customQuery: 'Hi Pharmacist, I need help with my prescriptions.',
            ),
          ),
          const SizedBox(width: 8),
          CircleActionButton(
            icon: Icons.notifications_none_rounded,
            tooltip: 'Prescription Alerts',
            showDot: true,
            onTap: () => showComingSoonSheet(
              context,
              title: 'Prescription Alerts & Expiry Reminders',
              description:
                  'Real-time notifications for pharmacist verification, refill reminders, and prescription expiry alerts are coming soon.',
              icon: Icons.notifications_active_outlined,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabs({
    required int activeCount,
    required int reviewCount,
    required int archivedCount,
  }) => SizedBox(
    height: 60,
    child: ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      scrollDirection: Axis.horizontal,
      children: [
        _tabChip(
          0,
          'Active Prescriptions',
          '$activeCount',
          Icons.shopping_bag_outlined,
        ),
        _tabChip(
          1,
          'Under Review',
          '$reviewCount',
          Icons.access_time_rounded,
        ),
        _tabChip(
          2,
          'Past & Expired',
          archivedCount > 0 ? '$archivedCount' : '',
          Icons.inventory_2_outlined,
        ),
      ],
    ),
  );

  Widget _tabChip(int index, String label, String count, IconData icon) {
    final selected = _tab == index;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? AppTheme.primary : Colors.white,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          onTap: () => setState(() => _tab = index),
          borderRadius: BorderRadius.circular(22),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11.5, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: selected
                    ? AppTheme.primary
                    : AppTheme.outlineBorder.withValues(alpha: 0.9),
              ),
              boxShadow: selected ? null : AppTheme.pillShadow,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: selected ? Colors.white : AppTheme.textSecondary,
                ),
                const SizedBox(width: 5),
                Text(
                  count.isNotEmpty ? '$label $count' : label,
                  style: TextStyle(
                    color: selected ? Colors.white : AppTheme.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _activeView(List<Prescription> list) {
    final hPad = AppTheme.horizontalPadding(context);
    return ListView(
      padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 28),
      children: [
        ...list.map(
          (p) {
            final displayTitle =
                (p.doctorName != null && p.doctorName!.trim().isNotEmpty)
                    ? p.doctorName!.trim()
                    : (p.fileName.trim().isNotEmpty
                        ? p.fileName.trim()
                        : 'Uploaded Prescription');
            final subtitle = p.status == PrescriptionStatus.approved
                ? '${p.id} • Valid 1 month'
                : '${p.id} • Uploaded ${_formatDate(p.createdAt)}';
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _prescriptionCard(
                rxId: p.id,
                rxStatus: p.status,
                name: displayTitle,
                subtitle: subtitle,
                date: _formatDate(p.createdAt),
                status: p.status.chipLabel,
              ),
            );
          },
        ),
        const SizedBox(height: 6),
        const PriorityTrustBanner(
          assetPath: AppAssets.shieldPlusPills,
        ),
      ],
    );
  }

  Widget _emptyView() => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: constraints.maxHeight - 52),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 104,
              height: 104,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: AppTheme.outlineBorder),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primary.withValues(alpha: .07),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: const DoctorMascot(size: 96),
            ),
            const SizedBox(height: 22),
            const Text(
              'Your prescriptions, all in one place',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 21,
                height: 1.2,
                fontWeight: FontWeight.bold,
                color: AppTheme.text,
              ),
            ),
            const SizedBox(height: 9),
            const Text(
              'Upload a prescription to get pharmacist support and manage refills securely.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.45,
                color: AppTheme.mutedText,
              ),
            ),
            const SizedBox(height: 26),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _uploadPrescription,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: const Text('Upload prescription'),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 54),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute<void>(builder: (_) => const Search())),
                icon: const Icon(Icons.shopping_basket_outlined),
                label: const Text('Browse OTC & wellness'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50),
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.lock_outline, size: 15, color: AppTheme.mutedText),
                SizedBox(width: 6),
                Text(
                  'Your documents are stored securely',
                  style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _uploadPrescription() async {
    final file = await showPrescriptionUploadSheet(context);
    if (!mounted || file == null) return;
    final uploadedRx = await Navigator.of(context).push<Prescription?>(
      MaterialPageRoute<Prescription?>(
        builder: (_) => PrescriptionReview(
          file: file,
          patientName: widget.patientName,
          patientId: widget.patientId,
          allergies: widget.allergies,
        ),
      ),
    );
    if (uploadedRx != null && mounted) {
      setState(() {
        _tab = 1;
      });
    }
  }

  Future<void> _reorderMeds(String? rxId) async {
    if (rxId == null) {
      AppToast.info(context, 'Opening medicines catalog...');
      Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const Search()),
      );
      return;
    }

    final cart = context.read<CartNotifier?>();
    final orders = context.read<OrdersProvider?>();
    int addedCount = 0;

    try {
      final detail = await ApiService.getPrescriptionById(rxId);
      final payload = detail?['data'] is Map<String, dynamic>
          ? detail!['data'] as Map<String, dynamic>
          : detail;

      if (payload != null) {
        final assocOrders = payload['associatedOrders'];
        final firstAssocOrder = assocOrders is List && assocOrders.isNotEmpty
            ? assocOrders.first
            : null;
        final linkedOrderId = (payload['orderId'] ??
                payload['lastOrderId'] ??
                (firstAssocOrder is Map
                    ? (firstAssocOrder['_id'] ?? firstAssocOrder['id'] ?? firstAssocOrder['orderId'])
                    : firstAssocOrder) ??
                (payload['order'] is Map ? (payload['order']['_id'] ?? payload['order']['id']) : null))
            ?.toString();

        if (linkedOrderId != null && linkedOrderId.isNotEmpty && orders != null) {
          await orders.reorderOrder(orderId: linkedOrderId, mode: 'REPLACE');
          await cart?.syncRemoteCart(force: true);
          addedCount = cart?.items.length ?? 1;
        } else {
          final rawList = payload['approvedMedicines'] ??
              payload['medicines'] ??
              payload['approvedQuotas'] ??
              payload['quotas'] ??
              payload['items'];
          if (rawList is List && cart != null) {
            for (final entry in rawList) {
              if (entry is! Map) continue;
              final med = entry['medicine'];
              final medId = (entry['medicineId'] ??
                      (med is Map ? (med['_id'] ?? med['id']) : med) ??
                      entry['_id'] ??
                      entry['id'])
                  ?.toString();
              if (medId == null || medId.isEmpty) continue;
              final qty = (entry['quantity'] as num?)?.toInt() ??
                  (entry['approvedQuantity'] as num?)?.toInt() ??
                  1;
              await cart.addMedicine(medId, quantity: qty > 0 ? qty : 1);
              addedCount++;
            }
          }
        }
      }
    } catch (_) {
      // Fall back to attaching the prescription so the user can still refill.
    }

    if (addedCount == 0 && (cart == null || cart.items.isEmpty)) {
      if (!mounted) return;
      AppToast.info(context, 'No medicines linked to this Rx yet. Add medicines first.');
      Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const Search()),
      );
      return;
    }

    final ok = cart != null ? await cart.attachPrescriptionId(rxId) : true;
    if (!mounted) return;
    if (!ok) {
      AppToast.error(context, cart.actionError ?? 'Could not attach prescription to cart.');
    } else if (addedCount > 0) {
      AppToast.success(context, 'Medicines & prescription added to cart!');
    } else {
      AppToast.success(context, 'Prescription linked! Add medicines to reorder.');
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const Cart()),
    );
  }

  Widget _prescriptionCard({
    required String name,
    required String subtitle,
    required String date,
    required String status,
    String? rxId,
    PrescriptionStatus rxStatus = PrescriptionStatus.approved,
  }) {
    final isApproved = rxStatus == PrescriptionStatus.approved;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE6F0F4)),
        boxShadow: AppTheme.softCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 58,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF7F9),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'Rx',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primary,
                          height: 1.05,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          date.split(' ').take(2).join(' ').toUpperCase(),
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.text,
                              letterSpacing: -0.2,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isApproved
                                  ? const Color(0xFFE8F8EE)
                                  : const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isApproved
                                      ? Icons.check_circle_rounded
                                      : Icons.schedule_rounded,
                                  size: 13,
                                  color: isApproved
                                      ? const Color(0xFF16A34A)
                                      : const Color(0xFFD97706),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  status.toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: isApproved
                                        ? const Color(0xFF15803D)
                                        : const Color(0xFF92400E),
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'For ${widget.patientName}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.mutedText,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.mutedText,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stackButtons = constraints.maxWidth < 265 ||
                    AppTheme.textScale(context) > 1.35;
                final reorderBtn = ElevatedButton.icon(
                  onPressed: () => _reorderMeds(rxId),
                  icon: const Icon(Icons.add_shopping_cart_rounded, size: 16),
                  label: const Text(
                    'Reorder All Meds',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                );
                final viewSlipBtn = OutlinedButton.icon(
                  onPressed: () => _showDocument(rxId, rxStatus),
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: const Text(
                    'View Slip',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.text,
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    side: const BorderSide(color: Color(0xFFDDE7EC)),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                );

                if (stackButtons) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      reorderBtn,
                      const SizedBox(height: 8),
                      viewSlipBtn,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(flex: 6, child: reorderBtn),
                    const SizedBox(width: 10),
                    Expanded(flex: 5, child: viewSlipBtn),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _archivedView(List<Prescription> list) {
    if (list.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
            decoration: _cardDecoration(),
            child: Column(
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceLow,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: const Icon(
                    Icons.history_edu_outlined,
                    color: AppTheme.textSecondary,
                    size: 34,
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'No expired prescriptions',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.text,
                  ),
                ),
                const SizedBox(height: 7),
                const Text(
                  'Past or expired prescriptions will appear here for your medical records.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: AppTheme.mutedText,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Past prescriptions',
              style: TextStyle(
                fontSize: 17,
                color: AppTheme.text,
                fontWeight: FontWeight.w700,
              ),
            ),
            _pill(
              '${list.length} records',
              Colors.white,
              AppTheme.textSecondary,
            ),
          ],
        ),
        const SizedBox(height: 14),
        ...list.map(
          (p) => Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _archiveCard(
              (p.doctorName != null && p.doctorName!.trim().isNotEmpty)
                  ? p.doctorName!.trim()
                  : (p.fileName.trim().isNotEmpty ? p.fileName.trim() : 'Uploaded Prescription'),
              'Prescription ${p.id}',
              'Expired on ${_formatDate(p.createdAt)}',
              p.fileName,
              'Archived prescription record',
              Colors.orange,
              rxId: p.id,
              status: p.status,
            ),
          ),
        ),
      ],
    );
  }

  Widget _archiveCard(
    String name,
    String subtitle,
    String expiry,
    String medicine,
    String detail,
    Color color, {
    String? rxId,
    PrescriptionStatus status = PrescriptionStatus.expired,
    bool first = false,
  }) => Container(
    padding: const EdgeInsets.all(18),
    decoration: _cardDecoration(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _iconTile(
              first ? Icons.badge_outlined : Icons.monitor_heart_outlined,
              size: 42,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const Divider(height: 22),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _pill(expiry, color.withValues(alpha: .13), color),
            if (first) ...[
              _pill(
                'No refills left',
                const Color(0xFFFFE0DE),
                Colors.red.shade700,
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFEAF9FD),
            borderRadius: BorderRadius.circular(15),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.medication_outlined,
                    color: AppTheme.primary,
                    size: 17,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'Prescribed medicines',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                medicine,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 15,
                    color: AppTheme.mutedText,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      detail,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (first)
          Column(
            children: [
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _uploadPrescription,
                  icon: const Icon(Icons.autorenew_rounded, size: 18),
                  label: const Text('Renew prescription'),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      onPressed: () => _showDocument(rxId, status),
                      icon: const Icon(Icons.visibility_outlined, size: 18),
                      label: const Text('View document'),
                    ),
                  ),
                  Expanded(
                    child: TextButton.icon(
                      onPressed: () => setState(() {
                        _tab = 0;
                      }),
                      icon: const Icon(Icons.unarchive_outlined, size: 18),
                      label: const Text('Restore'),
                    ),
                  ),
                ],
              ),
            ],
          )
        else
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _showDocument(rxId, status),
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: const Text('View document'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _uploadPrescription,
                  icon: const Icon(Icons.upload_file, size: 16),
                  label: const Text('Upload new'),
                ),
              ),
            ],
          ),
      ],
    ),
  );

  Widget _underReviewView(List<Prescription> list) {
    if (list.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
            decoration: _cardDecoration(),
            child: Column(
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: AppTheme.primaryContainer,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: const Icon(
                    Icons.fact_check_outlined,
                    color: AppTheme.primary,
                    size: 34,
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Nothing under review yet',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.text,
                  ),
                ),
                const SizedBox(height: 7),
                const Text(
                  'Upload a clear prescription and our pharmacy team will review it. You can follow its progress here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: AppTheme.mutedText,
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _uploadPrescription,
                    icon: const Icon(Icons.upload_file_rounded),
                    label: const Text('Upload prescription'),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        ...list.map(
          (p) => Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(18),
            decoration: _cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Prescription submitted',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.text,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${p.fileName} · ${_formatDate(p.createdAt)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _pill(
                      p.status.chipLabel.toUpperCase(),
                      AppTheme.infoBg,
                      AppTheme.infoText,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryContainer.withValues(alpha: .65),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 18,
                        color: AppTheme.primary,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Most reviews are completed within 30–45 minutes',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                const PrescriptionProgressStep(
                  icon: Icons.check_rounded,
                  title: 'Prescription uploaded',
                  done: true,
                ),
                const PrescriptionProgressStep(
                  icon: Icons.medical_information_outlined,
                  title: 'Pharmacist review',
                  active: true,
                ),
                const PrescriptionProgressStep(
                  icon: Icons.shopping_bag_outlined,
                  title: 'Medicines added to cart',
                ),
                const PrescriptionProgressStep(
                  icon: Icons.credit_card_outlined,
                  title: 'Ready for payment',
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () => _showDocument(p.id, p.status),
                  icon: const Icon(Icons.manage_search_outlined, size: 17),
                  label: const Text('Manage & View Details'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 42),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  BoxDecoration _cardDecoration() => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: const Color(0xFFD9EDF2)),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: .025),
        blurRadius: 10,
        offset: const Offset(0, 3),
      ),
    ],
  );

  Widget _iconTile(IconData icon, {double size = 44}) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: const Color(0xFFDDF6FB),
      borderRadius: BorderRadius.circular(size == 48 ? size / 2 : 12),
    ),
    child: Icon(icon, color: AppTheme.primary, size: size * .48),
  );

  Widget _pill(String text, Color bg, Color fg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 12, color: fg, fontWeight: FontWeight.w600),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );

  void _showInfo() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Your Prescription Vault'),
      content: const Text(
        'Your prescriptions are stored securely and are only used to help pharmacists verify your medicines and refills.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Got it'),
        ),
      ],
    ),
  );

  void _showDocument([
    String? rxId,
    PrescriptionStatus status = PrescriptionStatus.approved,
  ]) {
    final rxProvider = context.read<PrescriptionProvider?>();
    final rx = rxId != null
        ? rxProvider?.prescriptions.cast<Prescription?>().firstWhere(
            (p) => p?.id == rxId,
            orElse: () => null,
          )
        : null;

    final docName = rx?.doctorName ?? 'Prescribing Physician';
    final docSpecialty = rx != null
        ? 'Prescription ${rx.id}'
        : 'Clinical Prescription';

    showPrescriptionDetailSheet(
      context,
      prescriptionId: rxId,
      status: rx?.status ?? status,
      doctorName: docName,
      doctorSpecialty: docSpecialty,
      onDelete: () async {
      if (rxId != null) {
        final prov = context.read<PrescriptionProvider?>();
        final res = await prov?.deletePrescription(rxId);
        final success = res?.success ?? true;
        if (!mounted) return;
        final cart = context.read<CartNotifier?>();
        if (cart?.prescriptionId == rxId) {
          await cart?.removePrescriptionId();
        }
        if (!mounted) return;
        if (success) {
          AppToast.show(
            context,
            'Prescription deleted permanently.',
            icon: Icons.delete_sweep_rounded,
            iconColor: const Color(0xFFFCA5A5),
          );
        } else {
          AppToast.error(
            context,
            res?.message ?? 'Could not delete prescription from server.',
          );
        }
      }
    },
  );
  }
}
