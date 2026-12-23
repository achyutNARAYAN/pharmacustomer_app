import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models/cart_item.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_toast.dart';
import '../prescriptions/prescription_review.dart';
import '../prescriptions/prescription_upload_sheet.dart';
import '../prescriptions/repositories/prescription_repository.dart';
import '../profile/providers/profile_notifier.dart';
import 'cart.dart';
import 'providers/cart_notifier.dart';

/// Unified entry point for adding a medicine to cart from any listing screen.
///
/// Ensures consistent feedback (`Added to cart · VIEW CART`) and prompts
/// once per cart when the first prescription-required medicine is added.
Future<void> addMedicineToCartWithFeedback(
  BuildContext context,
  CartItem item, {
  bool useImmediateSync = false,
}) async {
  final cart = context.read<CartNotifier>();
  final wasPromptEligible = item.requiresPrescription && cart.shouldPromptForRx;
  if (useImmediateSync) {
    cart.addMedicine(
      item.id,
      quantity: item.quantity.clamp(1, 50),
      localFallback: item,
    );
  } else {
    cart.add(item);
  }

  final label = item.quantity > 1
      ? '${item.quantity} × ${item.name} added to cart'
      : '${item.name} added to cart';

  if (wasPromptEligible && context.mounted) {
    final attached = await showRxPromptSheet(context, medicineName: item.name);
    if (!context.mounted || attached) return;
  }

  if (!context.mounted) return;
  AppToast.cart(
    context,
    label,
    onViewCart: () => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const Cart()),
    ),
  );
}

/// Shows the once-per-cart prompt when an Rx medicine is added without an
/// attached prescription. Choosing "Later" suppresses further prompts until
/// the cart is cleared or emptied.
///
/// Returns `true` if a prescription was uploaded and attached to the cart.
Future<bool> showRxPromptSheet(
  BuildContext context, {
  required String medicineName,
}) async {
  final cart = context.read<CartNotifier>();
  if (!cart.shouldPromptForRx) return false;

  final uploadNow = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppTheme.warningBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.description_outlined,
                    color: Color(0xFFB45309),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Prescription required',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.text,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '$medicineName needs a valid doctor\'s prescription before checkout. You can upload it now or attach it later in your cart.',
              style: const TextStyle(
                fontSize: 13.5,
                color: AppTheme.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Later'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.pop(ctx, true),
                    icon: const Icon(Icons.upload_file, size: 18),
                    label: const Text('Upload now'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  if (!context.mounted) return false;
  if (uploadNow != true) {
    cart.dismissRxPrompt();
    return false;
  }

  final file = await showPrescriptionUploadSheet(context, fromCart: true);
  if (file == null || !context.mounted) {
    if (context.mounted) cart.dismissRxPrompt();
    return false;
  }

  final profile = context.read<ProfileNotifier?>();
  final pName = (profile?.name.isNotEmpty ?? false) ? profile!.name : 'Customer';

  final uploadedRx = await Navigator.of(context).push<Prescription?>(
    MaterialPageRoute<Prescription?>(
      builder: (_) => PrescriptionReview(
        file: file,
        patientName: pName,
      ),
    ),
  );

  if (uploadedRx != null && context.mounted) {
    final uploadName =
        (uploadedRx.doctorName != null && uploadedRx.doctorName!.trim().isNotEmpty)
            ? uploadedRx.doctorName!.trim()
            : uploadedRx.fileName;
    final attached = await cart.attachPrescriptionId(
      uploadedRx.id,
      prescriptionName: uploadName,
    );
    if (!context.mounted) return attached;
    if (attached) {
      AppToast.success(context, 'Prescription attached to your cart.');
      return true;
    }
  }
  if (context.mounted) cart.dismissRxPrompt();
  return false;
}
