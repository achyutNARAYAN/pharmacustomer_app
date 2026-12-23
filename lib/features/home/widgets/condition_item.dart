import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../category/category_detail.dart';

/// Single icon + label used in the "Browse by Condition" row.
class ConditionItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color iconColor;
  final String categoryName;

  const ConditionItem({
    super.key,
    required this.icon,
    required this.label,
    required this.iconColor,
    required this.categoryName,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => CategoryDetail(categoryName: categoryName)),
      ),
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(19),
              border: Border.all(color: AppTheme.outlineBorder),
              boxShadow: [
                BoxShadow(color: iconColor.withValues(alpha: 0.12), blurRadius: 8, offset: const Offset(0, 3)),
              ],
            ),
            child: Icon(icon, color: iconColor, size: 24),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 34,
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                height: 1.2,
                fontWeight: FontWeight.w500,
                color: AppTheme.text,
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}
