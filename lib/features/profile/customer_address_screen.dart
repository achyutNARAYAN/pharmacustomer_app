import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/atmospheric_background.dart';
import '../../core/widgets/circle_action_button.dart';
import 'models/customer_address.dart';
import 'providers/customer_address_provider.dart';
import 'repositories/address_repository.dart';
import 'widgets/add_edit_address_sheet.dart';
import 'widgets/customer_address_card.dart';

/// Screen for 5. CUSTOMER ADDRESS MANAGEMENT in Profile.
///
/// Customers can maintain multiple addresses (HOME, WORK, OTHER).
/// Validates whether the PIN code is serviceable before allowing order placement.
class CustomerAddressManagementScreen extends StatelessWidget {
  final String userName;
  final String userPhone;

  const CustomerAddressManagementScreen({
    super.key,
    this.userName = '',
    this.userPhone = '',
  });

  @override
  Widget build(BuildContext context) {
    // If CustomerAddressProvider is already provided in ancestor (e.g. from MultiProvider),
    // we use it. Otherwise, we instantiate a local ChangeNotifierProvider.
    final existingProvider = _findAncestorProvider(context);
    if (existingProvider != null) {
      return _AddressManagementView(
        userName: userName,
        userPhone: userPhone,
      );
    }

    return ChangeNotifierProvider<CustomerAddressProvider>(
      create: (_) => CustomerAddressProvider(ApiServiceAddressRepository())..refresh(),
      child: _AddressManagementView(
        userName: userName,
        userPhone: userPhone,
      ),
    );
  }

  static CustomerAddressProvider? _findAncestorProvider(BuildContext context) {
    try {
      return Provider.of<CustomerAddressProvider>(context, listen: false);
    } catch (_) {
      return null;
    }
  }
}

class _AddressManagementView extends StatefulWidget {
  final String userName;
  final String userPhone;

  const _AddressManagementView({
    required this.userName,
    required this.userPhone,
  });

  @override
  State<_AddressManagementView> createState() => _AddressManagementViewState();
}

class _AddressManagementViewState extends State<_AddressManagementView> {
  AddressType? _selectedFilter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<CustomerAddressProvider>().ensureLoaded();
      }
    });
  }

  Future<void> _openAddAddress() async {
    final provider = context.read<CustomerAddressProvider>();
    final newAddress = await AddEditAddressSheet.show(
      context,
      defaultContactName: widget.userName,
      defaultContactMobile: widget.userPhone,
    );

    if (newAddress != null && mounted) {
      final saved = await provider.addAddress(newAddress);
      if (!mounted) return;
      if (saved != null) {
        AppToast.success(context, '${saved.typeKey} address added successfully!');
      } else {
        AppToast.error(context, provider.error ?? 'Failed to save address. Please try again.');
      }
    }
  }

  Future<void> _openEditAddress(CustomerAddress address) async {
    final provider = context.read<CustomerAddressProvider>();
    final updated = await AddEditAddressSheet.show(
      context,
      initialAddress: address,
      defaultContactName: widget.userName,
      defaultContactMobile: widget.userPhone,
    );

    if (updated != null && mounted) {
      final success = await provider.updateAddress(updated);
      if (!mounted) return;
      if (success) {
        AppToast.success(context, '${updated.typeKey} address updated successfully!');
      } else {
        AppToast.error(context, provider.error ?? 'Failed to update address. Please try again.');
      }
    }
  }

  Future<void> _confirmDelete(CustomerAddress address) async {
    final confirmed = await showPharmaConfirmSheet(
      context,
      title: 'Delete Address?',
      message:
          'Are you sure you want to remove this ${address.typeKey} address?\n\n${address.displayDetails}',
      confirmLabel: 'Delete',
      icon: Icons.delete_outline_rounded,
      destructive: true,
    );

    if (confirmed && mounted) {
      final provider = context.read<CustomerAddressProvider>();
      await provider.deleteAddress(address.id);
      if (!mounted) return;
      if (provider.error != null) {
        AppToast.error(context, provider.error!);
      } else {
        AppToast.info(context, '${address.typeKey} address removed.');
      }
    }
  }

  Future<void> _setDefaultAddress(CustomerAddressProvider provider, String addressId) async {
    await provider.setDefault(addressId);
    if (!mounted || provider.error == null) return;
    AppToast.error(context, provider.error!);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Column(
        children: [
          const PharmaSubpageHeader(title: 'Saved Addresses'),
          Expanded(
            child: Consumer<CustomerAddressProvider>(
              builder: (context, provider, _) {
                if (provider.loading && provider.addresses.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }

                final allAddresses = provider.addresses;
                final filteredAddresses = provider.filterByType(_selectedFilter);

                return AppTheme.constrainWidth(
                  RefreshIndicator(
                    onRefresh: provider.refresh,
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        AppTheme.horizontalPadding(context),
                        8,
                        AppTheme.horizontalPadding(context),
                        24,
                      ),
                      children: [
                        // Type Filter Chips: ALL | HOME | WORK | OTHER
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.only(right: 8),
                          child: Row(
                            children: [
                      _filterChip(
                        label: 'All (${allAddresses.length})',
                        isSelected: _selectedFilter == null,
                        onTap: () => setState(() => _selectedFilter = null),
                      ),
                      const SizedBox(width: 8),
                      _filterChip(
                        label: 'HOME (${allAddresses.where((a) => a.addressType == AddressType.home).length})',
                        icon: Icons.home_rounded,
                        isSelected: _selectedFilter == AddressType.home,
                        onTap: () => setState(() => _selectedFilter = AddressType.home),
                      ),
                      const SizedBox(width: 8),
                      _filterChip(
                        label: 'WORK (${allAddresses.where((a) => a.addressType == AddressType.work).length})',
                        icon: Icons.business_rounded,
                        isSelected: _selectedFilter == AddressType.work,
                        onTap: () => setState(() => _selectedFilter = AddressType.work),
                      ),
                      const SizedBox(width: 8),
                      _filterChip(
                        label: 'OTHER (${allAddresses.where((a) => a.addressType == AddressType.other).length})',
                        icon: Icons.location_on_rounded,
                        isSelected: _selectedFilter == AddressType.other,
                        onTap: () => setState(() => _selectedFilter = AddressType.other),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                if (filteredAddresses.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.location_off_outlined,
                            size: 54,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _selectedFilter == null
                                ? 'No delivery addresses saved yet.'
                                : 'No ${_selectedFilter!.key} addresses saved.',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Add your home or work address for fast delivery.',
                            style: TextStyle(fontSize: 13, color: AppTheme.mutedText),
                          ),
                          const SizedBox(height: 18),
                          ElevatedButton.icon(
                            onPressed: _openAddAddress,
                            icon: const Icon(Icons.add_location_alt_outlined),
                            label: const Text('Add New Address'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...filteredAddresses.asMap().entries.map((entry) {
                    final address = entry.value;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: CustomerAddressCard(
                        address: address,
                        isSelected: provider.selectedAddress?.id == address.id,
                        onTap: () => provider.selectAddress(address),
                        onEdit: () => _openEditAddress(address),
                        onDelete: () => _confirmDelete(address),
                        onSetDefault: () => _setDefaultAddress(provider, address.id),
                      ),
                    );
                  }),
              ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: Consumer<CustomerAddressProvider>(
        builder: (context, provider, _) {
          final filtered = provider.filterByType(_selectedFilter);
          if (filtered.isEmpty) return const SizedBox.shrink();
          return PharmaFloatingBottomBar(
            child: ElevatedButton.icon(
              onPressed: _openAddAddress,
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26),
                ),
              ),
              icon: const Icon(Icons.add_location_alt_rounded),
              label: const Text(
                'Add New Address',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _filterChip({
    required String label,
    IconData? icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primary : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppTheme.primary : const Color(0xFFD3E7EB),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 14,
                color: isSelected ? Colors.white : AppTheme.primary,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: isSelected ? Colors.white : AppTheme.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
