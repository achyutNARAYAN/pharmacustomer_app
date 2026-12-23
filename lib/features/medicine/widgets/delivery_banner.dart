import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme.dart';
import '../../cart/address.dart';
import '../../profile/providers/customer_address_provider.dart';
import '../../profile/providers/profile_notifier.dart';

/// Location banner shown at the top of MedicineDetail.
///
/// Reflects the real selected location state instead of claiming delivery
/// availability when no address has been chosen (F04).
class DeliveryBanner extends StatelessWidget {
  const DeliveryBanner({super.key});

  String? _resolveLocationLabel(BuildContext context) {
    final addressProvider = context.watch<CustomerAddressProvider?>();
    final selected =
        addressProvider?.selectedAddress ?? addressProvider?.defaultAddress;
    if (selected != null) {
      final parts = [
        if (selected.city.trim().isNotEmpty) selected.city.trim(),
        if (selected.pinCode.trim().isNotEmpty) selected.pinCode.trim(),
      ];
      if (parts.isNotEmpty) return parts.join(' · ');
      if (selected.displayDetails.trim().isNotEmpty) {
        return selected.displayDetails.trim();
      }
    }

    if (addressProvider?.hasLoaded == true) {
      return null;
    }

    final profile = context.watch<ProfileNotifier?>();
    final raw = profile?.address.trim() ?? '';
    if (raw.isNotEmpty &&
        raw != 'Set delivery location' &&
        raw != 'Primary Delivery Location') {
      return raw;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final locationLabel = _resolveLocationLabel(context);
    final hasLocation = locationLabel != null;

    return Semantics(
      button: true,
      label: hasLocation
          ? 'Delivering to $locationLabel. Tap to change location'
          : 'Set delivery location to check availability',
      child: Material(
        color: hasLocation ? AppTheme.primaryContainer : AppTheme.warningBg,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const Address()),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    Icon(
                      hasLocation
                          ? Icons.location_on_outlined
                          : Icons.add_location_alt_outlined,
                      size: 16,
                      color: hasLocation
                          ? AppTheme.primaryDark
                          : AppTheme.warningTextStrong,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        hasLocation
                            ? 'Delivering to $locationLabel'
                            : 'Set delivery location to check availability',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: hasLocation
                              ? AppTheme.primaryDark
                              : AppTheme.warningTextStrong,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: hasLocation
                          ? AppTheme.primaryDark
                          : AppTheme.warningTextStrong,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
