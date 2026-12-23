import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme.dart';
import '../../features/cart/cart.dart';
import '../../features/cart/providers/cart_notifier.dart';

/// Shared app-bar cart icon button with a live item-count badge and TalkBack
/// label (F03 / F09 / F15).
class CartIconButton extends StatelessWidget {
  final Color? iconColor;
  final Color badgeColor;
  final VoidCallback? onPressed;

  const CartIconButton({
    super.key,
    this.iconColor,
    this.badgeColor = AppTheme.primary,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<CartNotifier>(
      builder: (context, cart, _) {
        final count = cart.totalCount;
        final tooltip = count > 0
            ? 'Cart, $count ${count == 1 ? 'item' : 'items'}'
            : 'Cart';
        return IconButton(
          tooltip: tooltip,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: onPressed ??
              () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(builder: (_) => const Cart()),
                  ),
          icon: Badge(
            isLabelVisible: count > 0,
            backgroundColor: badgeColor,
            textColor: Colors.white,
            label: ExcludeSemantics(
              child: Text(
                count > 99 ? '99+' : '$count',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            child: Icon(
              Icons.shopping_bag_outlined,
              color: iconColor ?? Theme.of(context).iconTheme.color,
            ),
          ),
        );
      },
    );
  }
}
