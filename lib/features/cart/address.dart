import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/circle_action_button.dart';
import '../cart/providers/cart_notifier.dart';
import '../profile/providers/profile_notifier.dart';
import '../profile/models/customer_address.dart';
import '../profile/widgets/add_edit_address_sheet.dart';
import '../profile/providers/customer_address_provider.dart';
import 'payment.dart';

class Address extends StatefulWidget {
  final bool? popOnSelect;
  const Address({super.key, this.popOnSelect = true});

  @override
  State<Address> createState() => _AddressState();
}

class _AddressState extends State<Address> {
  String? _selectedId;
  bool _allocating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadRemoteAddresses();
    });
  }

  Future<void> _loadRemoteAddresses() async {
    if (ApiService.token == null) return;
    try {
      await context.read<CustomerAddressProvider>().ensureLoaded();
    } catch (_) {}
  }

  CustomerAddress? _resolveSelected(
    List<CustomerAddress> addresses,
    CustomerAddressProvider provider,
  ) {
    if (addresses.isEmpty) return null;
    if (_selectedId != null) {
      for (final a in addresses) {
        if (a.id == _selectedId) return a;
      }
    }
    final providerSelected = provider.selectedAddress;
    if (providerSelected != null) {
      for (final a in addresses) {
        if (a.id == providerSelected.id) return a;
      }
    }
    return provider.defaultAddress ?? addresses.first;
  }

  Future<void> _deleteAddress(
    CustomerAddressProvider provider,
    CustomerAddress target,
  ) async {
    if (target.id.isEmpty || ApiService.token == null) return;
    await provider.deleteAddress(target.id);
    if (!mounted) return;
    if (provider.error != null) {
      AppToast.error(context, provider.error!);
      return;
    }
    if (_selectedId == target.id) {
      setState(() => _selectedId = null);
    }
  }

  Future<void> _editAddress(
    CustomerAddressProvider provider, {
    CustomerAddress? initial,
  }) async {
    final profile = context.read<ProfileNotifier>();

    final picked = await AddEditAddressSheet.show(
      context,
      initialAddress: initial,
      defaultContactName: profile.name,
      defaultContactMobile: profile.phoneNumber,
    );
    if (!mounted || picked == null || picked.addressLine1.isEmpty) {
      return;
    }

    try {
      if (initial == null || picked.id.isEmpty) {
        final saved = await provider.addAddress(picked);
        if (saved == null) {
          throw Exception(provider.error ?? 'Failed to save address.');
        }
        provider.selectAddress(saved);
        if (mounted) setState(() => _selectedId = saved.id);
        if (!mounted) return;
        context
            .read<ProfileNotifier>()
            .updateAddress(saved.label, saved.displayDetails);
      } else {
        final saved = await provider.updateAddress(picked);
        if (!saved) {
          throw Exception(provider.error ?? 'Failed to update address.');
        }
        if (mounted) setState(() => _selectedId = picked.id);
        if (!mounted) return;
        context
            .read<ProfileNotifier>()
            .updateAddress(picked.label, picked.displayDetails);
        AppToast.success(context, 'Address updated successfully.');
      }
    } catch (e) {
      if (mounted) {
        final err = e
            .toString()
            .replaceAll('ValidationFailure: ', '')
            .replaceAll('NetworkFailure: ', '')
            .replaceAll('Exception: ', '');
        AppToast.error(context, err);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final addressProvider = context.watch<CustomerAddressProvider>();
    final addresses = addressProvider.addresses;
    final selectedAddress = _resolveSelected(addresses, addressProvider);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Column(
        children: [
          PharmaSubpageHeader(
            title: 'Select Delivery Address',
            trailing: addresses.isNotEmpty
                ? OutlinedButton.icon(
                    onPressed: () => _editAddress(addressProvider),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppTheme.primaryDark,
                      side: BorderSide(
                        color: AppTheme.primary.withValues(alpha: 0.35),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      minimumSize: const Size(0, 36),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text(
                      'Add new',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  )
                : null,
          ),
          Expanded(
            child: addressProvider.loading && addresses.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : AppTheme.constrainWidth(
                    ListView(
                      padding: EdgeInsets.fromLTRB(
                        AppTheme.horizontalPadding(context),
                        8,
                        AppTheme.horizontalPadding(context),
                        16,
                      ),
                      children: [
                        const Padding(
                          padding: EdgeInsets.fromLTRB(2, 4, 2, 10),
                          child: Text(
                            'SAVED ADDRESSES',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
                              color: AppTheme.mutedText,
                            ),
                          ),
                        ),
                if (addresses.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.location_off_outlined,
                            size: 48,
                            color: AppTheme.mutedText,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'No addresses saved yet.',
                            style: TextStyle(color: AppTheme.textSecondary),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            onPressed: () => _editAddress(addressProvider),
                            icon: const Icon(Icons.add),
                            label: const Text('Add Address'),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...addresses.asMap().entries.map((entry) {
                    final index = entry.key;
                    final address = entry.value;
                    final contact = (address.contactName.isNotEmpty ||
                            address.contactMobile.isNotEmpty)
                        ? '${address.contactName} • ${address.contactMobile}'
                        : null;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _AddressCard(
                        label: address.label,
                        details: address.displayDetails,
                        contactInfo: contact,
                        selected: selectedAddress?.id == address.id,
                        isDefault: address.isDefault || index == 0,
                        onTap: () => setState(() => _selectedId = address.id),
                        onEdit: () =>
                            _editAddress(addressProvider, initial: address),
                        onDelete: addresses.length > 1
                            ? () => _deleteAddress(addressProvider, address)
                            : null,
                      ),
                    );
                  }),
              ],
            ),
          ),
          ),
        ],
      ),
      bottomNavigationBar: selectedAddress == null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(18, 8, 18, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on,
                        size: 18,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'Delivering to: ${selectedAddress.label}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(27),
                        ),
                      ),
                      onPressed: _allocating
                          ? null
                          : () async {
                              context
                                  .read<ProfileNotifier>()
                                  .setAddress(selectedAddress.displayDetails);
                              addressProvider.selectAddress(selectedAddress);

                              final cart = context.read<CartNotifier>();
                              final addrId = selectedAddress.id;
                              if (cart.items.isNotEmpty) {
                                if (addrId.isNotEmpty &&
                                    ApiService.token != null) {
                                  setState(() => _allocating = true);
                                  final ok = await cart.allocateStore(addrId);
                                  if (!context.mounted) return;
                                  setState(() => _allocating = false);

                                  if (!ok && cart.actionError != null) {
                                    AppToast.error(context, cart.actionError!);
                                    return;
                                  }
                                } else if (ApiService.token != null) {
                                  AppToast.error(
                                    context,
                                    'Save this address before checking delivery availability.',
                                  );
                                  return;
                                }
                              }
                              if (!context.mounted) return;

                              if (widget.popOnSelect == true) {
                                Navigator.pop(context, selectedAddress);
                                return;
                              }

                              final needsRx = !cart.isLocked &&
                                  cart.hasRxLines &&
                                  !cart.hasPrescriptionAttached;
                              if (needsRx) {
                                AppToast.info(
                                  context,
                                  'Please attach a prescription in your cart to proceed.',
                                );
                                if (Navigator.canPop(context)) {
                                  Navigator.pop(context, selectedAddress);
                                }
                                return;
                              }

                              Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => const Payment(),
                                ),
                              );
                            },
                      child: _allocating
                          ? const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                ),
                                SizedBox(width: 12),
                                Text('Checking Pharmacy Availability'),
                              ],
                            )
                          : const Text('Deliver to this Address'),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _AddressCard extends StatelessWidget {
  const _AddressCard({
    required this.label,
    required this.details,
    required this.selected,
    required this.isDefault,
    required this.onTap,
    required this.onEdit,
    this.onDelete,
    this.contactInfo,
  });

  final String label, details;
  final String? contactInfo;
  final bool selected, isDefault;
  final VoidCallback onTap, onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(22),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? AppTheme.primary : const Color(0xFFD5E8ED),
            width: selected ? 2 : 1.3,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: selected ? AppTheme.primary : AppTheme.mutedText,
                  size: 23,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (isDefault)
                  const Padding(
                    padding: EdgeInsets.only(right: 2),
                    child: Text(
                      'DEFAULT',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primary,
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: 'Edit $label address',
                  onPressed: onEdit,
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 19,
                    color: AppTheme.textSecondary,
                  ),
                ),
                if (onDelete != null)
                  IconButton(
                    tooltip: 'Delete $label address',
                    onPressed: onDelete,
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 19,
                      color: Colors.redAccent,
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 37),
              child: Text(
                details,
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  height: 1.45,
                ),
              ),
            ),
            if (contactInfo != null && contactInfo!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(left: 37),
                child: Text(
                  contactInfo!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.mutedText,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
