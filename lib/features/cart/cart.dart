import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../cart/providers/cart_notifier.dart';
import '../../core/providers/load_status.dart';
import '../../core/models/cart_item.dart';
import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/circle_action_button.dart';
import '../../core/widgets/medicine_image.dart';
import '../../core/widgets/pharma_illustrations.dart';
import 'models/cart_models.dart';
import '../prescriptions/providers/prescription_provider.dart';
import '../prescriptions/repositories/prescription_repository.dart';
import '../prescriptions/prescription_vault.dart';
import '../prescriptions/prescription_upload_sheet.dart';
import '../prescriptions/prescription_review.dart';
import '../profile/providers/profile_notifier.dart';
import '../profile/providers/customer_address_provider.dart';
import '../profile/providers/patient_profiles_provider.dart';
import '../profile/models/patient_profile.dart';
import '../profile/widgets/add_edit_address_sheet.dart';
import '../profile/widgets/add_edit_patient_sheet.dart';
import 'address.dart';
import 'checkout_blocker.dart';
import 'payment.dart';
import 'coupon_offers.dart';

class Cart extends StatelessWidget {
  const Cart({super.key});

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartNotifier>();
    final rxProvider = context.watch<PrescriptionProvider?>();
    final isHydrating = cart.status == LoadStatus.hydrating;
    final profile = context.watch<ProfileNotifier?>();
    final addressProvider = context.watch<CustomerAddressProvider?>();
    final activeAddress =
        addressProvider?.selectedAddress ?? addressProvider?.defaultAddress;
    final lockedAddressId =
        cart.isLocked ? cart.remoteCart?.deliveryAddress?.addressId : null;

    final hasValidAddress = hasValidCheckoutAddress(
      isLocked: cart.isLocked,
      lockedAddressId: lockedAddressId,
      selectedOrDefaultAddress: activeAddress,
      hasLoadedAddressProvider: addressProvider?.hasLoaded ?? false,
      fallbackProfileAddress: profile?.address,
    );
    final displayAddress = activeAddress?.displayDetails ??
        (hasValidAddress && profile != null
            ? profile.address
            : 'Select delivery address');

    final freeDeliveryThresholdPaise = cart.freeDeliveryThresholdPaise;
    final currentPaise = cart.itemsTotalPaise;
    final isFreeDelivery = currentPaise >= freeDeliveryThresholdPaise || cart.items.isEmpty;
    final neededForFreeDelivery = (freeDeliveryThresholdPaise - currentPaise).clamp(0, freeDeliveryThresholdPaise);

    final requiresRx = cart.hasRxLines;
    final hasRxAttached = cart.hasPrescriptionAttached;
    final blocker = resolveCheckoutBlocker(
      isLocked: cart.isLocked,
      hasValidAddress: hasValidAddress,
      requiresRx: requiresRx,
      hasRxAttached: hasRxAttached,
    );
    final firstRxName = firstRxItemName(cart.items);
    final blockerReason = switch (blocker) {
      CheckoutBlocker.noAddress =>
        'Add a delivery address to proceed to checkout',
      CheckoutBlocker.prescriptionMissing => firstRxName != null
          ? 'Attach a prescription for $firstRxName'
          : 'Attach an approved prescription to proceed',
      null => null,
    };
    final ctaLabel = cart.isLocked
        ? 'Continue Checkout'
        : switch (blocker) {
            CheckoutBlocker.noAddress => 'Add delivery address',
            CheckoutBlocker.prescriptionMissing => 'Attach prescription',
            null => 'Proceed to Checkout',
          };

    String? attachedRxName = cart.attachedPrescriptionName;
    PrescriptionStatus? attachedRxStatus;
    if (cart.prescriptionId != null && rxProvider != null) {
      final targetId = cart.prescriptionId!;
      for (final p in rxProvider.prescriptions) {
        final matchesId = p.id == targetId;
        final matchesLocalId = p.localId != null && p.localId == targetId;
        final matchesSubstring = (p.id.length >= 8 && targetId.contains(p.id)) ||
            (targetId.length >= 8 && p.id.contains(targetId));
        if (matchesId || matchesLocalId || matchesSubstring) {
          attachedRxStatus = p.status;
          attachedRxName ??= (p.doctorName != null && p.doctorName!.trim().isNotEmpty)
              ? p.doctorName!.trim()
              : p.fileName;
          break;
        }
      }
    }
    final rxStatus = attachedRxStatus ?? PrescriptionStatus.noneAttached;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Column(
        children: [
          PharmaSubpageHeader(
            title: 'Your Cart (${cart.totalCount})',
            trailing: cart.items.isNotEmpty
                ? CircleActionButton(
                    icon: Icons.delete_outline_rounded,
                    tooltip: 'Clear Cart',
                    size: 38,
                    iconSize: 19,
                    iconColor: cart.isLocked ? AppTheme.textDisabled : AppTheme.text,
                    onTap: cart.isLocked ? () {} : () => _confirmClearCart(context, cart),
                  )
                : null,
          ),
          Expanded(
            child: isHydrating
                ? const Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(AppTheme.primary),
                    ),
                  )
                : cart.items.isEmpty
                    ? _EmptyCartView()
                    : AppTheme.constrainWidth(
                        RefreshIndicator(
                          onRefresh: () => cart.refresh(),
                          child: ListView(
                            padding: EdgeInsets.fromLTRB(
                              AppTheme.horizontalPadding(context),
                              8,
                              AppTheme.horizontalPadding(context),
                              24,
                            ),
                            children: [
                      if (cart.isLocked) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF8E1),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.amber.shade300),
                          ),
                          child: Text(
                            cart.remainingHoldSeconds > 0
                                ? 'Your items are reserved for ${cart.remainingHoldFormatted}. Continue checkout to finish this order; cart items are temporarily locked.'
                                : 'The inventory hold expired. Continue checkout to recheck availability.',
                            style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                          ),
                        ),
                      ],

                      // 1. Unified Delivery Address + Ordering For Context Card
                      _DeliveryContextCard(
                        addressText: displayAddress,
                        hasValidAddress: hasValidAddress,
                        selectedPatient: cart.selectedPatient,
                        fallbackSelfName: (profile?.name.isNotEmpty ?? false)
                            ? profile!.name
                            : 'Self',
                        isLocked: cart.isLocked,
                        onChangeAddress: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const Address(),
                          ),
                        ),
                        onChangePatient: () => _openPatientPicker(context, cart),
                      ),
                      const SizedBox(height: 12),

                      // 2. Free Delivery Threshold Banner
                      _FreeDeliveryBanner(
                        isFreeDelivery: isFreeDelivery,
                        neededForFreeDelivery: neededForFreeDelivery,
                        currentPaise: currentPaise,
                        thresholdPaise: freeDeliveryThresholdPaise,
                      ),
                      const SizedBox(height: 12),

                      // 3. Live Catalogue Warnings (Price Change / Stale items)
                      if (cart.warnings.isNotEmpty) ...[
                        ...cart.warnings.map((warning) => _WarningBanner(warning: warning)),
                        const SizedBox(height: 12),
                      ],

                      // 4. Unified Medicines Card
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFDCECF0)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.025),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Review Items',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.text,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.surfaceLow,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '${cart.totalCount} ${cart.totalCount == 1 ? 'item' : 'items'}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.primaryDark,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Divider(height: 1, color: Color(0xFFEDF5F7)),
                            for (var i = 0; i < cart.items.length; i++) ...[
                              _CartItemTile(
                                item: cart.items[i],
                                isLocked: cart.isLocked,
                              ),
                              if (i < cart.items.length - 1)
                                const Divider(
                                  height: 1,
                                  indent: 16,
                                  endIndent: 16,
                                  color: Color(0xFFEDF5F7),
                                ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 5. Schedule H Prescription Compliance Card
                      _PrescriptionComplianceCard(
                        requiresPrescription: requiresRx,
                        hasPrescriptionAttached: hasRxAttached,
                        isLocked: cart.isLocked,
                        rxStatus: rxStatus,
                        attachedPrescriptionId: cart.prescriptionId,
                        attachedPrescriptionName: attachedRxName,
                        onAttachPressed: () => _openPrescriptionPicker(context, cart),
                        onChangePressed: () => _openPrescriptionPicker(context, cart),
                        onRemovePressed: () async {
                          await cart.removePrescriptionId();
                          if (context.mounted) {
                            AppToast.info(context, 'Prescription detached from order');
                          }
                        },
                      ),
                      const SizedBox(height: 12),

                      // 6. Applied Coupon / Promo Bar
                      _CouponPromoCard(
                        appliedCoupon: cart.couponCode,
                        discountPaise: cart.discountPaise,
                        onOpenCoupons: () => showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                          ),
                          builder: (ctx) => CouponOffers(
                            applied: cart.couponCode != null,
                            onApply: (c) {},
                          ),
                        ),
                        onRemoveCoupon: () => cart.removeCouponCode(),
                      ),
                      const SizedBox(height: 12),

                      // 7. Authoritative FinTech Bill Summary (in Paise)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFDCECF0)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.025),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Bill Details',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.text,
                                  ),
                                ),
                                Text(
                                  '${cart.totalCount} ${cart.totalCount == 1 ? 'unit' : 'units'}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.mutedText,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            const Divider(height: 1, color: Color(0xFFEDF5F7)),
                            const SizedBox(height: 12),
                            _BillRow(
                              label: 'Items total',
                              value: cart.remoteCart?.formattedItemsTotal ??
                                  '₹${(cart.itemsTotalPaise / 100).toStringAsFixed(0)}',
                            ),
                            if (cart.discountPaise > 0) ...[
                              const SizedBox(height: 8),
                              _BillRow(
                                label: 'Coupon discount (${cart.couponCode})',
                                value: '−${cart.remoteCart?.formattedDiscount ?? "₹${(cart.discountPaise / 100).toStringAsFixed(0)}"}',
                                valueColor: AppTheme.successText,
                              ),
                            ],
                            const SizedBox(height: 8),
                            _BillRow(
                              label: 'Delivery fee',
                              value: cart.remoteCart?.formattedDeliveryFee ??
                                  (isFreeDelivery ? 'FREE' : '₹40'),
                              valueColor: isFreeDelivery ? AppTheme.successText : null,
                            ),
                            const SizedBox(height: 8),
                            const _BillRow(
                              label: 'Handling & packaging',
                              value: 'FREE',
                              valueColor: AppTheme.successText,
                            ),
                            const SizedBox(height: 8),
                            const _BillRow(
                              label: 'Taxes (GST included)',
                              value: 'Included',
                            ),
                            const SizedBox(height: 12),
                            const Divider(height: 1, color: Color(0xFFEDF5F7)),
                            const SizedBox(height: 12),
                            _BillRow(
                              label: 'To Pay',
                              value: cart.remoteCart?.formattedTotalPayable ??
                                  '₹${(cart.totalPayablePaise / 100).toStringAsFixed(0)}',
                              bold: true,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                      ),
          ),
        ],
      ),
      bottomNavigationBar: cart.items.isEmpty
          ? null
          : Container(
              decoration: BoxDecoration(
                color: Colors.white,
                border: const Border(top: BorderSide(color: Color(0xFFE2EFF2))),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 16,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (blockerReason != null) ...[
                      Semantics(
                        liveRegion: true,
                        child: Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF8E1),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFFFCD34D),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                blocker == CheckoutBlocker.noAddress
                                    ? Icons.location_off_outlined
                                    : Icons.description_outlined,
                                size: 16,
                                color: const Color(0xFFB45309),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  blockerReason,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF92400E),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(27),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                        minimumSize: const Size(double.infinity, 54),
                      ),
                      onPressed: cart.isStoreAllocating
                          ? null
                          : () async {
                              if (cart.isLocked) {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => const Payment(),
                                  ),
                                );
                                return;
                              }
                              if (blocker == CheckoutBlocker.noAddress) {
                                _handleMissingAddress(context);
                                return;
                              }
                              if (blocker == CheckoutBlocker.prescriptionMissing) {
                                _openPrescriptionPicker(context, cart);
                                return;
                              }
                              final addrId = activeAddress?.id ?? '';
                              if (addrId.isNotEmpty &&
                                  ApiService.token != null &&
                                  !cart.isStoreAllocatedFor(addrId)) {
                                final ok = await cart.allocateStore(addrId);
                                if (!context.mounted) return;
                                if (!ok) {
                                  if (cart.actionError != null) {
                                    AppToast.error(context, cart.actionError!);
                                  }
                                  return;
                                }
                              }
                              if (!context.mounted) return;
                              Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => const Payment(),
                                ),
                              );
                            },
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    cart.remoteCart?.formattedTotalPayable ??
                                        '₹${(cart.totalPayablePaise / 100).toStringAsFixed(0)}',
                                    maxLines: 1,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      height: 1.15,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  'TOTAL PAYABLE',
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.4,
                                    color: Colors.white.withValues(alpha: 0.9),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (cart.isStoreAllocating) ...[
                                const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  'Checking availability…',
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ] else ...[
                                Text(
                                  ctaLabel,
                                  maxLines: 1,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Icon(Icons.arrow_forward_rounded, size: 18),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  void _confirmClearCart(BuildContext context, CartNotifier cart) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Shopping Cart?'),
        content: const Text('Are you sure you want to remove all items from your cart?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.error),
            onPressed: () {
              Navigator.pop(ctx);
              cart.clearAll();
            },
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
  }

  bool _prescriptionMatchesPatient(Prescription p, PatientProfile patient) {
    if (p.patientId != null &&
        p.patientId!.trim().isNotEmpty &&
        p.patientId!.trim() == patient.id.trim()) {
      return true;
    }
    final rxName = p.patientName?.trim().toLowerCase() ?? '';
    final pName = patient.name.trim().toLowerCase();
    return rxName.isNotEmpty && pName.isNotEmpty && rxName == pName;
  }

  Future<void> _openPatientPicker(
    BuildContext context,
    CartNotifier cart,
  ) async {
    final patientsProvider = context.read<PatientProfilesProvider?>();
    if (patientsProvider != null && patientsProvider.profiles.length <= 1) {
      await patientsProvider.refresh();
    }
    if (!context.mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final provider = ctx.watch<PatientProfilesProvider?>();
        final patients = List<PatientProfile>.from(
          provider?.profiles ?? const <PatientProfile>[],
        )..sort((a, b) {
            if (a.isSelf != b.isSelf) return a.isSelf ? -1 : 1;
            return b.lastUpdated.compareTo(a.lastUpdated);
          });

        final activeId = cart.selectedPatient?.id ?? 'self';

        return Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: AppTheme.outlineBorder,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Who is this order for?',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.text,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Prescriptions & allergies will match the selected patient',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.mutedText,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppTheme.mutedText,
                        ),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(ctx).size.height * 0.45,
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: patients.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, index) {
                        final patient = patients[index];
                        final isSelected = patient.isSelf
                            ? (cart.selectedPatient == null ||
                                cart.selectedPatient!.isSelf)
                            : (activeId == patient.id ||
                                cart.selectedPatient?.name == patient.name);

                        return Material(
                          color: isSelected
                              ? AppTheme.primaryContainer.withValues(alpha: 0.45)
                              : const Color(0xFFF8FAFC),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: isSelected
                                  ? AppTheme.primary
                                  : const Color(0xFFE2E8F0),
                              width: isSelected ? 1.5 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            onTap: () {
                              cart.selectPatient(
                                patient.isSelf ? null : patient,
                              );
                              Navigator.pop(ctx);

                              // Warn gently if an attached prescription belongs to someone else.
                              if (cart.prescriptionId != null) {
                                final rxProvider =
                                    context.read<PrescriptionProvider?>();
                                final attached = rxProvider?.prescriptions
                                    .where((r) => r.id == cart.prescriptionId)
                                    .firstOrNull;
                                if (attached != null &&
                                    !patient.isSelf &&
                                    !_prescriptionMatchesPatient(
                                      attached,
                                      patient,
                                    )) {
                                  AppToast.info(
                                    context,
                                    'Selected ${patient.name}. Please verify the attached prescription belongs to them.',
                                  );
                                }
                              }
                            },
                            leading: CircleAvatar(
                              backgroundColor: isSelected
                                  ? AppTheme.primary
                                  : Colors.white,
                              child: Icon(
                                patient.isSelf
                                    ? Icons.person_rounded
                                    : Icons.people_rounded,
                                size: 20,
                                color: isSelected
                                    ? Colors.white
                                    : AppTheme.primary,
                              ),
                            ),
                            title: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    patient.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      color: AppTheme.text,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: AppTheme.outlineBorder,
                                    ),
                                  ),
                                  child: Text(
                                    patient.relationName,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.primaryDark,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            subtitle: patient.allergies.isNotEmpty
                                ? Text(
                                    'Allergies: ${patient.allergies.join(', ')}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.warningText,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  )
                                : (patient.chronicConditions.isNotEmpty
                                    ? Text(
                                        patient.chronicConditions.join(', '),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppTheme.mutedText,
                                        ),
                                      )
                                    : null),
                            trailing: isSelected
                                ? const Icon(
                                    Icons.check_circle_rounded,
                                    color: AppTheme.primary,
                                  )
                                : null,
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        final created = await showAddEditPatientSheet(context);
                        if (created == null || !context.mounted) return;
                        if (patientsProvider != null) {
                          try {
                            await patientsProvider.save(created, add: true);
                            if (!context.mounted) return;
                            final savedMatch = patientsProvider.profiles
                                .where(
                                  (p) =>
                                      !p.isSelf &&
                                      p.name.trim().toLowerCase() ==
                                          created.name.trim().toLowerCase(),
                                )
                                .firstOrNull;
                            cart.selectPatient(savedMatch ?? created);
                            AppToast.success(
                              context,
                              'Ordering for ${created.name} (${created.relationName})',
                            );
                          } catch (_) {
                            if (context.mounted) {
                              AppToast.error(
                                context,
                                'Could not save family member. Please try again.',
                              );
                            }
                          }
                        } else {
                          cart.selectPatient(created);
                        }
                      },
                      icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                      label: const Text('Add New Family Member'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleMissingAddress(BuildContext context) async {
    final addressProvider = context.read<CustomerAddressProvider?>();
    final profile = context.read<ProfileNotifier?>();

    // If the user has zero saved addresses, open Add Address directly (1 tap less).
    if (addressProvider != null && addressProvider.addresses.isEmpty) {
      final picked = await AddEditAddressSheet.show(
        context,
        defaultContactName: profile?.name ?? '',
        defaultContactMobile: profile?.phoneNumber ?? '',
      );
      if (!context.mounted || picked == null || picked.addressLine1.isEmpty) {
        return;
      }
      final saved = await addressProvider.addAddress(picked);
      if (!context.mounted) return;
      if (saved != null) {
        addressProvider.selectAddress(saved);
        profile?.updateAddress(saved.label, saved.displayDetails);
        AppToast.success(context, 'Delivery address saved.');
      } else {
        AppToast.error(
          context,
          addressProvider.error ?? 'Could not save address. Please try again.',
        );
      }
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const Address()),
    );
  }

  Future<void> _handlePrescriptionUpload(BuildContext context, CartNotifier cart) async {
    final file = await showPrescriptionUploadSheet(context, fromCart: true);
    if (file == null || !context.mounted) return;

    PatientProfile? selectedPatient = cart.selectedPatient;
    if (selectedPatient == null) {
      final patientsProvider = context.read<PatientProfilesProvider?>();
      if (patientsProvider != null && patientsProvider.profiles.isEmpty) {
        await patientsProvider.refresh();
      }
      if (!context.mounted) return;
      final patients = patientsProvider?.profiles ?? const <PatientProfile>[];
      if (patients.length == 1) {
        selectedPatient = patients.first;
      } else if (patients.length > 1) {
        selectedPatient = await showModalBottomSheet<PatientProfile>(
          context: context,
          builder: (ctx) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                const Padding(
                  padding: EdgeInsets.all(18),
                  child: Text('Who is this prescription for?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                ...patients.map((patient) => ListTile(
                      leading: const Icon(Icons.person_outline),
                      title: Text(patient.name),
                      subtitle: Text(patient.relationName),
                      trailing: patient.isDefault ? const Icon(Icons.check_circle, color: AppTheme.primary) : null,
                      onTap: () => Navigator.pop(ctx, patient),
                    )),
              ],
            ),
          ),
        );
        if (selectedPatient == null || !context.mounted) return;
        cart.selectPatient(selectedPatient.isSelf ? null : selectedPatient);
      }
    }

    final profile = context.read<ProfileNotifier?>();
    final pName = selectedPatient?.name ??
        ((profile?.name.isNotEmpty ?? false) ? profile!.name : 'Customer');

    final uploadedRx = await Navigator.of(context).push<Prescription?>(
      MaterialPageRoute<Prescription?>(
        builder: (_) => PrescriptionReview(
          file: file,
          patientName: pName,
          patientId: selectedPatient?.id,
        ),
      ),
    );

    if (uploadedRx != null && context.mounted) {
      // Automatically link this verified uploaded prescription to the cart
      final uploadName = (uploadedRx.doctorName != null && uploadedRx.doctorName!.trim().isNotEmpty)
          ? uploadedRx.doctorName!.trim()
          : uploadedRx.fileName;
      final attached = await cart.attachPrescriptionId(uploadedRx.id, prescriptionName: uploadName);

      if (!context.mounted) return;
      if (attached) {
        AppToast.success(context, 'Prescription "${uploadedRx.fileName}" uploaded and attached!');
      } else {
        AppToast.error(
          context,
          cart.actionError ?? 'Prescription uploaded, but could not be attached to cart yet.',
        );
      }
    }
  }

  void _openPrescriptionPicker(BuildContext context, CartNotifier cart) {
    // Skip the empty vault sheet when the account has zero prescriptions (F19).
    // Keep the picker if the account has prescriptions even when a selected
    // family member has none, so the user can toggle "All (N)" or upload.
    final rxProvider = context.read<PrescriptionProvider?>();
    if (rxProvider != null && rxProvider.prescriptions.isEmpty) {
      _handlePrescriptionUpload(context, cart);
      return;
    }

    var showAllAccountRx = !cart.isOrderingForFamilyMember;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final rxProvider = ctx.watch<PrescriptionProvider?>();
          final rawPrescriptions = rxProvider?.prescriptions ?? [];
          final selectedPatient = cart.selectedPatient;
          final filteredPrescriptions = (!showAllAccountRx &&
                  selectedPatient != null &&
                  !selectedPatient.isSelf)
              ? rawPrescriptions
                  .where((p) => _prescriptionMatchesPatient(p, selectedPatient))
                  .toList()
              : rawPrescriptions;
          final prescriptions = List<Prescription>.from(filteredPrescriptions)
            ..sort((a, b) {
              final aSelected = cart.prescriptionId == a.id;
              final bSelected = cart.prescriptionId == b.id;
              if (aSelected && !bSelected) return -1;
              if (!aSelected && bSelected) return 1;

              final aApproved = a.status == PrescriptionStatus.approved;
              final bApproved = b.status == PrescriptionStatus.approved;
              if (aApproved && !bApproved) return -1;
              if (!aApproved && bApproved) return 1;

              final aReview = a.status == PrescriptionStatus.underReview;
              final bReview = b.status == PrescriptionStatus.underReview;
              if (aReview && !bReview) return -1;
              if (!aReview && bReview) return 1;

              return b.createdAt.compareTo(a.createdAt);
            });

          return Material(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.80,
              child: SafeArea(
                top: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Handle & Header
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 16, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: Container(
                              width: 40,
                              height: 4,
                              decoration: BoxDecoration(
                                color: AppTheme.outlineBorder,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Select Verified Prescription',
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.text,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      (selectedPatient != null &&
                                              !selectedPatient.isSelf &&
                                              !showAllAccountRx)
                                          ? 'Showing prescriptions for ${selectedPatient.name}'
                                          : 'Attach an approved prescription belonging to your account',
                                      style: const TextStyle(
                                        color: AppTheme.mutedText,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Close',
                                onPressed: () => Navigator.pop(ctx),
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: AppTheme.mutedText,
                                ),
                              ),
                            ],
                          ),
                          if (selectedPatient != null &&
                              !selectedPatient.isSelf &&
                              rawPrescriptions.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: [
                                ChoiceChip(
                                  label: Text('For ${selectedPatient.name}'),
                                  selected: !showAllAccountRx,
                                  showCheckmark: false,
                                  selectedColor: AppTheme.primary,
                                  backgroundColor: Colors.white,
                                  side: BorderSide(
                                    color: !showAllAccountRx
                                        ? AppTheme.primary
                                        : AppTheme.outlineBorder,
                                  ),
                                  labelStyle: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: !showAllAccountRx
                                        ? Colors.white
                                        : AppTheme.text,
                                  ),
                                  onSelected: (_) => setSheetState(
                                    () => showAllAccountRx = false,
                                  ),
                                ),
                                ChoiceChip(
                                  label: Text(
                                    'All (${rawPrescriptions.length})',
                                  ),
                                  selected: showAllAccountRx,
                                  showCheckmark: false,
                                  selectedColor: AppTheme.primary,
                                  backgroundColor: Colors.white,
                                  side: BorderSide(
                                    color: showAllAccountRx
                                        ? AppTheme.primary
                                        : AppTheme.outlineBorder,
                                  ),
                                  labelStyle: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: showAllAccountRx
                                        ? Colors.white
                                        : AppTheme.text,
                                  ),
                                  onSelected: (_) => setSheetState(
                                    () => showAllAccountRx = true,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const Divider(height: 1),

                    // Scrollable Prescription Items
                    Expanded(
                      child: prescriptions.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(24),
                              child: Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.description_outlined, size: 48, color: AppTheme.mutedText),
                                    const SizedBox(height: 12),
                                    Text(
                                      (selectedPatient != null &&
                                              !selectedPatient.isSelf &&
                                              !showAllAccountRx)
                                          ? 'No prescriptions found for ${selectedPatient.name}'
                                          : 'No prescriptions uploaded yet',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      (selectedPatient != null &&
                                              !selectedPatient.isSelf &&
                                              !showAllAccountRx)
                                          ? 'Upload a prescription for ${selectedPatient.name} or tap "All" above.'
                                          : 'Upload your doctor prescription to proceed with checkout',
                                      style: const TextStyle(color: AppTheme.mutedText, fontSize: 13),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                              itemCount: prescriptions.length,
                              separatorBuilder: (_, _) => const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final p = prescriptions[index];
                                final isApproved = p.status == PrescriptionStatus.approved;
                                final isUnderReview = p.status == PrescriptionStatus.underReview;
                                final isSelected = cart.prescriptionId == p.id;
                                final dateStr = '${p.createdAt.day}/${p.createdAt.month}/${p.createdAt.year}';

                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  child: Row(
                                    children: [
                                      Icon(
                                        isApproved
                                            ? Icons.verified_user
                                            : isUnderReview
                                                ? Icons.schedule
                                                : Icons.error_outline,
                                        color: isApproved
                                            ? AppTheme.primary
                                            : isUnderReview
                                                ? Colors.amber.shade800
                                                : AppTheme.mutedText,
                                        size: 24,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              (p.doctorName != null && p.doctorName!.trim().isNotEmpty)
                                                  ? p.doctorName!.trim()
                                                  : (p.fileName.contains('invoice_') || p.fileName.contains('customerId'))
                                                      ? 'Prescription #${p.id.length > 8 ? p.id.substring(0, 8) : p.id}'
                                                      : p.fileName,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 14,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              isApproved
                                                  ? 'Status: Verified & Approved • $dateStr'
                                                  : isUnderReview
                                                      ? 'Status: Under review (Pharmacist checking) • $dateStr'
                                                      : 'Status: ${p.status.chipLabel} • $dateStr',
                                              style: TextStyle(
                                                color: isApproved ? AppTheme.primary : AppTheme.mutedText,
                                                fontSize: 12,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            if (p.patientName?.trim().isNotEmpty == true)
                                              Text(
                                                'For ${p.patientName}',
                                                style: const TextStyle(color: AppTheme.mutedText, fontSize: 12),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      if (isSelected)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                          decoration: BoxDecoration(
                                            color: AppTheme.successBg,
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: const Text(
                                            'Attached ✓',
                                            style: TextStyle(
                                              color: AppTheme.successText,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12,
                                            ),
                                          ),
                                        )
                                      else if (isApproved)
                                        InkWell(
                                          onTap: () async {
                                            final displayName = (p.doctorName != null && p.doctorName!.trim().isNotEmpty)
                                                ? p.doctorName!.trim()
                                                : p.fileName;
                                            final success = await cart.attachPrescriptionId(
                                              p.id,
                                              prescriptionName: displayName,
                                            );
                                            if (!ctx.mounted) return;
                                            Navigator.pop(ctx);
                                            if (context.mounted) {
                                              if (success) {
                                                AppToast.success(context, 'Prescription "$displayName" attached to cart!');
                                              } else {
                                                AppToast.error(
                                                  context,
                                                  cart.actionError ??
                                                      'Could not attach prescription. Please ensure it is verified and approved.',
                                                );
                                              }
                                            }
                                          },
                                          borderRadius: BorderRadius.circular(10),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                            decoration: BoxDecoration(
                                              color: AppTheme.primary,
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: const Text(
                                              'Attach',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        )
                                      else
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          decoration: BoxDecoration(
                                            color: isUnderReview ? const Color(0xFFFEF3C7) : const Color(0xFFF1F5F9),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(
                                              color: isUnderReview ? const Color(0xFFFDE68A) : const Color(0xFFE2E8F0),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (isUnderReview) ...[
                                                const Icon(Icons.schedule, size: 13, color: Color(0xFFB45309)),
                                                const SizedBox(width: 4),
                                              ],
                                              Text(
                                                isUnderReview ? 'In Review' : 'Unavailable',
                                                style: TextStyle(
                                                  color: isUnderReview ? const Color(0xFF92400E) : AppTheme.mutedText,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),

                    // Bottom Action Buttons (Never Overflows!)
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: double.infinity,
                            height: 46,
                            child: ElevatedButton.icon(
                              onPressed: () {
                                Navigator.pop(ctx);
                                _handlePrescriptionUpload(context, cart);
                              },
                              icon: const Icon(Icons.upload_file),
                              label: Text(
                                (selectedPatient != null &&
                                        !selectedPatient.isSelf)
                                    ? 'Upload Rx for ${selectedPatient.name}'
                                    : 'Upload New Prescription',
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            height: 44,
                            child: OutlinedButton.icon(
                              onPressed: () {
                                final profile = context.read<ProfileNotifier?>();
                                final pName = (selectedPatient != null &&
                                        selectedPatient.name.trim().isNotEmpty)
                                    ? selectedPatient.name
                                    : ((profile?.name.isNotEmpty ?? false)
                                        ? profile!.name
                                        : 'Customer');
                                Navigator.pop(ctx);
                                Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => PrescriptionVault(
                                      patientName: pName,
                                      patientId: selectedPatient?.id,
                                      allergies: selectedPatient?.allergies ??
                                          const [],
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.folder_shared_outlined),
                              label: const Text('Open Prescription Vault'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _DeliveryContextCard extends StatelessWidget {
  final String addressText;
  final bool hasValidAddress;
  final PatientProfile? selectedPatient;
  final String fallbackSelfName;
  final bool isLocked;
  final VoidCallback onChangeAddress;
  final VoidCallback onChangePatient;

  const _DeliveryContextCard({
    required this.addressText,
    required this.hasValidAddress,
    required this.selectedPatient,
    required this.fallbackSelfName,
    required this.isLocked,
    required this.onChangeAddress,
    required this.onChangePatient,
  });

  @override
  Widget build(BuildContext context) {
    final isFamily = selectedPatient != null && !selectedPatient!.isSelf;
    final patientLabel = isFamily
        ? '${selectedPatient!.name} (${selectedPatient!.relationName})'
        : '$fallbackSelfName (Self)';
    final allergies = selectedPatient?.allergies ?? const <String>[];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasValidAddress
              ? const Color(0xFFDCECF0)
              : const Color(0xFFFCD34D),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          // Row 1: Express Delivery Address (or warning-tinted Add action)
          Material(
            color: hasValidAddress ? Colors.transparent : AppTheme.warningBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
            child: InkWell(
              onTap: onChangeAddress,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: hasValidAddress
                              ? AppTheme.primaryContainer
                              : Colors.white,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          hasValidAddress
                              ? Icons.bolt_rounded
                              : Icons.add_location_alt_outlined,
                          color: hasValidAddress
                              ? AppTheme.primary
                              : AppTheme.warningTextStrong,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              hasValidAddress
                                  ? 'Express Delivery'
                                  : 'Add delivery address',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: hasValidAddress
                                    ? AppTheme.text
                                    : AppTheme.warningTextStrong,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              hasValidAddress
                                  ? addressText
                                  : 'Required to check availability & checkout',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: hasValidAddress
                                    ? AppTheme.mutedText
                                    : AppTheme.warningTextStrong,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        hasValidAddress ? 'Change' : 'Add',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: hasValidAddress
                              ? AppTheme.primary
                              : AppTheme.warningTextStrong,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          const Divider(height: 1, indent: 14, endIndent: 14, color: Color(0xFFEDF5F7)),

          // Row 2: Ordering For Patient
          InkWell(
            onTap: isLocked ? null : onChangePatient,
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      isFamily ? Icons.people_rounded : Icons.person_outline_rounded,
                      color: AppTheme.primaryDark,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        RichText(
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          text: TextSpan(
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppTheme.mutedText,
                            ),
                            children: [
                              const TextSpan(text: 'Ordering for '),
                              TextSpan(
                                text: patientLabel,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (allergies.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Allergies: ${allergies.join(', ')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.warningText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (!isLocked) ...[
                    const SizedBox(width: 8),
                    const Text(
                      'Change',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyCartView extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: AppTheme.constrainWidth(
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const MedicalBagIllustration(size: 132),
              const SizedBox(height: 18),
              const Text(
                'Your Cart is Empty',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.text,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Looks like you haven’t added any medicines or health products yet.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppTheme.mutedText,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () => Navigator.popUntil(context, (r) => r.isFirst),
                  style: ElevatedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                    ),
                  ),
                  child: const Text('Browse Medicines'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton(
                  onPressed: () {
                    final profileName = context.read<ProfileNotifier?>()?.name.trim() ?? '';
                    Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => PrescriptionVault(
                          patientName: profileName.isNotEmpty ? profileName : 'Self',
                        ),
                      ),
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    backgroundColor: const Color(0xFFF3FBFD),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                  ),
                  child: const Text('Upload Prescription'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FreeDeliveryBanner extends StatelessWidget {
  final bool isFreeDelivery;
  final int neededForFreeDelivery;
  final int currentPaise;
  final int thresholdPaise;

  const _FreeDeliveryBanner({
    required this.isFreeDelivery,
    required this.neededForFreeDelivery,
    required this.currentPaise,
    required this.thresholdPaise,
  });

  @override
  Widget build(BuildContext context) {
    final progress = (currentPaise / thresholdPaise).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: isFreeDelivery ? const Color(0xFFECFDF5) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isFreeDelivery ? const Color(0xFFA7F3D0) : const Color(0xFFDCECF0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isFreeDelivery ? Icons.verified_rounded : Icons.local_shipping_outlined,
                color: isFreeDelivery ? AppTheme.successText : AppTheme.primary,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isFreeDelivery
                      ? 'FREE Delivery unlocked (₹40 saved)'
                      : 'Add ₹${(neededForFreeDelivery / 100).toStringAsFixed(0)} more for FREE delivery',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: isFreeDelivery ? AppTheme.successText : AppTheme.text,
                  ),
                ),
              ),
            ],
          ),
          if (!isFreeDelivery) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4.5,
                backgroundColor: AppTheme.surfaceLow,
                valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.primary),
                semanticsLabel: 'Free delivery progress',
                semanticsValue:
                    'Add ₹${(neededForFreeDelivery / 100).toStringAsFixed(0)} more for free delivery',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WarningBanner extends StatelessWidget {
  final CartWarning warning;
  const _WarningBanner({required this.warning});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFFB74D)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, color: Color(0xFFE65100), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              warning.message,
              style: const TextStyle(fontSize: 12, color: Color(0xFFE65100), height: 1.3),
            ),
          ),
        ],
      ),
    );
  }
}

class _CartItemTile extends StatelessWidget {
  final CartItem item;
  final bool isLocked;
  const _CartItemTile({required this.item, required this.isLocked});

  @override
  Widget build(BuildContext context) {
    final cart = context.read<CartNotifier>();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 54,
            height: 54,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: MedicineImage(
              id: item.id,
              name: item.name,
              fit: BoxFit.contain,
              fallbackIcon: Icons.medication_outlined,
              fallbackIconSize: 26,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppTheme.text,
                  ),
                ),
                if (item.pack.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    item.pack,
                    style: const TextStyle(color: AppTheme.mutedText, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      '₹${item.total.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        color: AppTheme.text,
                      ),
                    ),
                    if (item.requiresPrescription) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: const Text(
                          'Rx',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.error,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Blinkit / Zepto solid primary stepper with accessible adjustable semantics
          Semantics(
            label: '${item.name} quantity',
            value: '${item.quantity}',
            increasedValue: item.quantity < 50 ? '${item.quantity + 1}' : null,
            decreasedValue: item.quantity > 0 ? '${item.quantity - 1}' : null,
            onIncrease: !isLocked && item.quantity < 50
                ? () => cart.add(item)
                : null,
            onDecrease: isLocked ? null : () => cart.remove(item.id),
            child: ExcludeSemantics(
              child: Container(
                height: 48,
                decoration: BoxDecoration(
                  color: isLocked ? AppTheme.mutedBg : AppTheme.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      onTap: isLocked ? null : () => cart.remove(item.id),
                      borderRadius: const BorderRadius.horizontal(left: Radius.circular(10)),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
                        child: Center(
                          child: Icon(
                            Icons.remove_rounded,
                            size: 18,
                            color: isLocked ? AppTheme.mutedText : Colors.white,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Text(
                        '${item.quantity}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: isLocked ? AppTheme.mutedText : Colors.white,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: !isLocked && item.quantity < 50 ? () => cart.add(item) : null,
                      borderRadius: const BorderRadius.horizontal(right: Radius.circular(10)),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
                        child: Center(
                          child: Icon(
                            Icons.add_rounded,
                            size: 18,
                            color: isLocked ? AppTheme.mutedText : Colors.white,
                          ),
                        ),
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
}

class _PrescriptionComplianceCard extends StatelessWidget {
  final bool requiresPrescription;
  final bool hasPrescriptionAttached;
  final bool isLocked;
  final PrescriptionStatus rxStatus;
  final String? attachedPrescriptionId;
  final String? attachedPrescriptionName;
  final VoidCallback onAttachPressed;
  final VoidCallback onChangePressed;
  final VoidCallback onRemovePressed;

  const _PrescriptionComplianceCard({
    required this.requiresPrescription,
    required this.hasPrescriptionAttached,
    required this.isLocked,
    required this.rxStatus,
    this.attachedPrescriptionId,
    this.attachedPrescriptionName,
    required this.onAttachPressed,
    required this.onChangePressed,
    required this.onRemovePressed,
  });

  String _cleanRxDisplayName() {
    final rawName = attachedPrescriptionName?.trim();
    if (rawName != null && rawName.isNotEmpty) {
      if (rawName.startsWith('Dr.') || rawName.startsWith('dr.')) {
        return rawName;
      }
      if (rawName.contains('invoice_') || rawName.contains('customerId')) {
        final match = RegExp(r'invoice_([A-Za-z0-9]{4,10})').firstMatch(rawName);
        if (match != null) {
          return 'Prescription #${match.group(1)}';
        }
        return 'Digital Rx Document';
      }
      if (rawName.length > 24) {
        final ext = rawName.contains('.') ? '.${rawName.split('.').last}' : '';
        return 'Prescription_${rawName.substring(0, 8)}$ext';
      }
      return rawName;
    }
    if (attachedPrescriptionId != null && attachedPrescriptionId!.trim().isNotEmpty) {
      final id = attachedPrescriptionId!.trim();
      return 'Prescription #${id.length > 8 ? id.substring(0, 8) : id}';
    }
    return 'Verified Clinical Rx';
  }

  @override
  Widget build(BuildContext context) {
    if (!requiresPrescription) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.outlineBorder.withValues(alpha: 0.6)),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppTheme.successBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.check_circle_rounded, color: AppTheme.successText, size: 20),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'No Prescription Required',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppTheme.text),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'All items in your cart are over-the-counter wellness products.',
                    style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (hasPrescriptionAttached) {
      final displayTitle = _cleanRxDisplayName();
      final isApproved = rxStatus == PrescriptionStatus.approved;
      final isInReview = rxStatus == PrescriptionStatus.underReview ||
          rxStatus == PrescriptionStatus.queued ||
          rxStatus == PrescriptionStatus.uploading;
      final isInvalid = rxStatus == PrescriptionStatus.rejected ||
          rxStatus == PrescriptionStatus.expired;

      final badgeText = isApproved
          ? 'VERIFIED'
          : isInReview
              ? 'IN REVIEW'
              : rxStatus == PrescriptionStatus.rejected
                  ? 'REJECTED'
                  : rxStatus == PrescriptionStatus.expired
                      ? 'EXPIRED'
                      : 'ATTACHED';
      final badgeIcon = isApproved
          ? Icons.check_rounded
          : isInReview
              ? Icons.schedule_rounded
              : isInvalid
                  ? Icons.error_outline_rounded
                  : Icons.attach_file_rounded;
      final badgeBg = isApproved
          ? AppTheme.successBg
          : isInReview
              ? AppTheme.warningBg
              : isInvalid
                  ? AppTheme.errorBg
                  : AppTheme.surfaceLow;
      final badgeBorder = isApproved
          ? const Color(0xFFBBF7D0)
          : isInReview
              ? const Color(0xFFFDE68A)
              : isInvalid
                  ? const Color(0xFFFECACA)
                  : AppTheme.outlineBorder;
      final badgeFg = isApproved
          ? AppTheme.successText
          : isInReview
              ? const Color(0xFFB45309)
              : isInvalid
                  ? AppTheme.error
                  : AppTheme.primaryDark;
      final subtitleText = isApproved
          ? 'Active for this order • Verified Rx'
          : isInReview
              ? 'Pending pharmacist verification'
              : rxStatus == PrescriptionStatus.rejected
                  ? 'Rejected — please attach a valid prescription'
                  : rxStatus == PrescriptionStatus.expired
                      ? 'Expired — please attach a current prescription'
                      : 'Active for this order • Checking status';

      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: badgeBorder, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: AppTheme.primary.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Bar: Shield Badge + Title + Status pill
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isApproved
                          ? Icons.verified_user_rounded
                          : Icons.description_outlined,
                      color: badgeFg,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Prescription Attached',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: AppTheme.text,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: badgeBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(badgeIcon, color: badgeFg, size: 12),
                        const SizedBox(width: 3),
                        Text(
                          badgeText,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: badgeFg,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Embedded Credential Card
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: const Icon(Icons.description_rounded, color: AppTheme.primary, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayTitle,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: AppTheme.text,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitleText,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Elegant "Change" pill
                    InkWell(
                      onTap: isLocked ? null : onChangePressed,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceLow,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFBCE3ED)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.swap_horiz_rounded, size: 14, color: AppTheme.primary),
                            SizedBox(width: 4),
                            Text(
                              'Change',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Bottom Micro-Footer: Registered Pharmacist note + Discrete Remove
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.verified_outlined, size: 13, color: AppTheme.mutedText),
                      SizedBox(width: 4),
                      Text(
                        'Dispensed after pharmacist review',
                        style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                      ),
                    ],
                  ),
                  InkWell(
                    onTap: isLocked ? null : onRemovePressed,
                    borderRadius: BorderRadius.circular(4),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Text(
                        'Remove',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.mutedText,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    // Prescription REQUIRED state
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFD8A8), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFD97706).withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF4E6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.assignment_late_outlined, color: Color(0xFFD97706), size: 18),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Prescription Required',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: AppTheme.text,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: const Text(
                    'REQUIRED',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFB45309),
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'An approved doctor\'s prescription is needed before dispatch for Rx medicines.',
              style: TextStyle(
                fontSize: 12.5,
                color: AppTheme.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: isLocked ? null : onAttachPressed,
                icon: const Icon(Icons.upload_file_rounded, size: 18),
                label: const Text(
                  'Attach or Upload Prescription',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.primary,
                  backgroundColor: AppTheme.surfaceLow.withValues(alpha: 0.55),
                  side: const BorderSide(color: AppTheme.primary, width: 1.3),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  minimumSize: const Size(double.infinity, 44),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CouponPromoCard extends StatelessWidget {
  final String? appliedCoupon;
  final int discountPaise;
  final VoidCallback onOpenCoupons;
  final VoidCallback onRemoveCoupon;

  const _CouponPromoCard({
    this.appliedCoupon,
    required this.discountPaise,
    required this.onOpenCoupons,
    required this.onRemoveCoupon,
  });

  @override
  Widget build(BuildContext context) {
    final hasCoupon = appliedCoupon != null && appliedCoupon!.isNotEmpty;

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: hasCoupon ? AppTheme.primary : const Color(0xFFDCECF0)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: hasCoupon ? null : onOpenCoupons,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: hasCoupon ? AppTheme.primaryContainer : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.local_offer_outlined,
                  size: 18,
                  color: hasCoupon ? AppTheme.primary : AppTheme.textSecondary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: hasCoupon
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Coupon \'$appliedCoupon\' applied',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                          Text(
                            'Saved ₹${(discountPaise / 100).toStringAsFixed(0)} on this order',
                            style: const TextStyle(fontSize: 12, color: AppTheme.successText, fontWeight: FontWeight.w600),
                          ),
                        ],
                      )
                    : const Text(
                        'Apply Coupon / Promo Code',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: AppTheme.text),
                      ),
              ),
              if (hasCoupon)
                TextButton(
                  onPressed: onRemoveCoupon,
                  child: const Text('Remove', style: TextStyle(color: AppTheme.error)),
                )
              else
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Select',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                    ),
                    SizedBox(width: 2),
                    Icon(Icons.chevron_right_rounded, size: 18, color: AppTheme.primary),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BillRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;
  const _BillRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: valueColor ?? (bold ? AppTheme.primaryDark : AppTheme.text),
            ),
          ),
        ],
      );
}
