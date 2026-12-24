import 'package:flutter/material.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/circle_action_button.dart';
import '../repositories/prescription_repository.dart';

Future<void> showPrescriptionDetailSheet(
  BuildContext context, {
  Future<void> Function()? onDelete,
  String? prescriptionId,
  PrescriptionStatus status = PrescriptionStatus.approved,
  String doctorName = 'Prescribing Physician',
  String doctorSpecialty = 'Clinical Prescription',
}) {
  final doc = doctorName;

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      Future<void> confirmDelete() async {
        final confirmed = await showPharmaConfirmSheet(
          sheetContext,
          title: 'Delete Prescription?',
          message:
              'Are you sure you want to permanently delete this prescription? This document will be removed from your vault and active carts.',
          confirmLabel: 'Delete Permanently',
          icon: Icons.delete_forever_outlined,
          destructive: true,
        );

        if (confirmed && sheetContext.mounted) {
          Navigator.pop(sheetContext);
          if (onDelete != null) {
            await onDelete();
          }
        }
      }

      return Material(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: SafeArea(
          child: AppTheme.constrainWidth(
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD7E3E5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE3F5F8),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Image.asset(
                          AppAssets.rxShieldDoc,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const Icon(
                            Icons.medical_information_outlined,
                            color: AppTheme.primary,
                            size: 26,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              doc,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.text,
                              ),
                            ),
                            Text(
                              doctorSpecialty,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      CircleActionButton(
                        icon: Icons.close_rounded,
                        tooltip: 'Close',
                        size: 34,
                        iconSize: 18,
                        backgroundColor: const Color(0xFFF1F5F9),
                        onTap: () => Navigator.pop(sheetContext),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                if (status == PrescriptionStatus.approved) ...[
                  ListTile(
                    leading: const _IconTile(Icons.shopping_bag_outlined),
                    title: const Text('Order Prescribed Medicines'),
                    subtitle: const Text(
                      'Automated cart loading • Express delivery available',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.pop(sheetContext),
                  ),
                  ListTile(
                    leading: const _IconTile(Icons.history),
                    title: const Text('View Refill & Dispense History'),
                    subtitle: const Text('Fulfillment log and verification timestamps'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.pop(sheetContext),
                  ),
                ],
                if (status == PrescriptionStatus.underReview ||
                    status == PrescriptionStatus.rejected ||
                    status == PrescriptionStatus.expired)
                  ListTile(
                    leading: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFEBEE),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.delete_forever_outlined, color: Colors.red, size: 21),
                    ),
                    title: const Text(
                      'Delete Prescription Permanently',
                      style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text('Remove file and records from account'),
                    trailing: const Icon(Icons.delete_outline, color: Colors.red),
                    onTap: confirmDelete,
                  ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      side: const BorderSide(color: AppTheme.outlineBorder),
                      foregroundColor: AppTheme.text,
                    ),
                    child: const Text('Close Sheet'),
                  ),
                ),
              ],
            ),
            ),
          ),
        ),
      );
    },
  );
}

class _IconTile extends StatelessWidget {
  final IconData icon;
  const _IconTile(this.icon);

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      color: const Color(0xFFDDF6FB),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(icon, color: AppTheme.primary, size: 21),
  );
}
