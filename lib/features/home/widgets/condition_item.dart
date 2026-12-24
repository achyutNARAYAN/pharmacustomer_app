import 'package:flutter/material.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/pharma_illustrations.dart';
import '../../category/category_detail.dart';

/// Single 3D-shaded pastel category tile used in Home's "Browse by Category" row.
class ConditionItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color iconColor;
  final Color pastelBgColor;
  final CategoryVisualKind? visualKind;
  final String categoryName;
  final VoidCallback? onTap;
  final bool isMoreTile;

  const ConditionItem({
    super.key,
    required this.icon,
    required this.label,
    required this.iconColor,
    required this.categoryName,
    this.pastelBgColor = const Color(0xFFE4F7FA),
    this.visualKind,
    this.onTap,
    this.isMoreTile = false,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap ??
            () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => CategoryDetail(categoryName: categoryName),
                  ),
                ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final tileSize = constraints.maxWidth.isFinite
                ? (constraints.maxWidth - 4).clamp(44.0, 62.0)
                : 58.0;
            final iconSize = (tileSize * 0.54).clamp(22.0, 32.0);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: tileSize,
                  height: tileSize,
                  decoration: BoxDecoration(
                    color:
                        isMoreTile ? const Color(0xFFF1F5F9) : pastelBgColor,
                    borderRadius: BorderRadius.circular(tileSize * 0.31),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.9),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: iconColor.withValues(alpha: 0.10),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Center(
                    child: isMoreTile
                        ? Icon(
                            Icons.grid_view_rounded,
                            color: const Color(0xFF475569),
                            size: iconSize * 0.85,
                          )
                        : (visualKind != null
                            ? Category3DIcon(
                                kind: visualKind!,
                                size: iconSize,
                              )
                            : Icon(
                                icon,
                                color: iconColor,
                                size: iconSize * 0.85,
                              )),
                  ),
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 28),
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.text,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
