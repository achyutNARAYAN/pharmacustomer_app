import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme.dart';
import '../../features/cart/cart.dart';
import '../../features/cart/providers/cart_notifier.dart';

/// Shared app-bar cart icon button with a live item-count badge and TalkBack
/// label (F03 / F09 / F15). Supports circular white pill styling for headers.
class CartIconButton extends StatelessWidget {
  final Color? iconColor;
  final Color badgeColor;
  final VoidCallback? onPressed;
  final bool circular;

  const CartIconButton({
    super.key,
    this.iconColor,
    this.badgeColor = AppTheme.error,
    this.onPressed,
    this.circular = false,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<CartNotifier>(
      builder: (context, cart, _) {
        final count = cart.totalCount;
        final tooltip = count > 0
            ? 'Cart, $count ${count == 1 ? 'item' : 'items'}'
            : 'Cart';
        final targetOnTap = onPressed ??
            () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const Cart()),
                );

        if (circular) {
          return Semantics(
            button: true,
            label: tooltip,
            child: Tooltip(
              message: tooltip,
              child: Material(
                color: Colors.white,
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: targetOnTap,
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppTheme.outlineBorder.withValues(alpha: 0.8),
                      ),
                      boxShadow: AppTheme.pillShadow,
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        Icon(
                          Icons.shopping_bag_outlined,
                          size: 20,
                          color: iconColor ?? AppTheme.text,
                        ),
                        if (count > 0)
                          Positioned(
                            top: -2,
                            right: -2,
                            child: ExcludeSemantics(
                              child: Container(
                                constraints: const BoxConstraints(
                                  minWidth: 18,
                                  minHeight: 18,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: badgeColor,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 1.5,
                                  ),
                                ),
                                child: Text(
                                  count > 99 ? '99+' : '$count',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return IconButton(
          tooltip: tooltip,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: targetOnTap,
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
