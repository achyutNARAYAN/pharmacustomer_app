import '../../core/models/cart_item.dart';
import '../profile/models/customer_address.dart';

/// Single source of truth for why checkout cannot proceed yet (F01 / F02 / F11).
enum CheckoutBlocker {
  noAddress,
  prescriptionMissing,
}

/// Resolves the highest-priority blocker for checkout.
///
/// Address is always resolved before prescription. When a cart is already
/// locked by an active inventory hold, it is allowed to continue checkout.
CheckoutBlocker? resolveCheckoutBlocker({
  required bool isLocked,
  required bool hasValidAddress,
  required bool requiresRx,
  required bool hasRxAttached,
}) {
  if (!hasValidAddress) return CheckoutBlocker.noAddress;
  if (isLocked) return null;
  if (requiresRx && !hasRxAttached) return CheckoutBlocker.prescriptionMissing;
  return null;
}

/// Resolves whether a real delivery address is available for checkout.
///
/// Prefers [addresses] from `CustomerAddressProvider` so deleting the last
/// saved address immediately blocks checkout instead of trusting stale
/// profile text.
bool hasValidCheckoutAddress({
  required bool isLocked,
  String? lockedAddressId,
  CustomerAddress? selectedOrDefaultAddress,
  bool hasLoadedAddressProvider = false,
  String? fallbackProfileAddress,
}) {
  if (isLocked && (lockedAddressId?.trim().isNotEmpty ?? false)) {
    return true;
  }
  if (selectedOrDefaultAddress != null) {
    return selectedOrDefaultAddress.id.trim().isNotEmpty ||
        selectedOrDefaultAddress.addressLine1.trim().isNotEmpty;
  }
  if (hasLoadedAddressProvider) {
    return false;
  }
  final fallback = fallbackProfileAddress?.trim() ?? '';
  return fallback.isNotEmpty &&
      fallback != 'Set delivery location' &&
      fallback != 'Primary Delivery Location';
}

/// Returns the first prescription-required medicine name in [items], if any.
String? firstRxItemName(List<CartItem> items) {
  for (final item in items) {
    if (item.requiresPrescription && item.name.trim().isNotEmpty) {
      return item.name.trim();
    }
  }
  return null;
}
