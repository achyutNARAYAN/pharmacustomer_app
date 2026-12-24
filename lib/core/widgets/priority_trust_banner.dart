import 'package:flutter/material.dart';

import '../constants/app_assets.dart';
import '../theme.dart';

/// Shared `"Your health, our priority"` trust banner shown on Rx Vault & Profile.
class PriorityTrustBanner extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onActionTap;
  final String assetPath;

  const PriorityTrustBanner({
    super.key,
    this.title = 'Your health, our priority',
    this.subtitle = 'All your prescriptions are safe, secure & always accessible.',
    this.actionLabel,
    this.onActionTap,
    this.assetPath = AppAssets.bottleShieldHero,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 310;
        final imgWidth = isNarrow ? 70.0 : 94.0;
        return Container(
          padding: EdgeInsets.fromLTRB(
            isNarrow ? 14 : 18,
            15,
            isNarrow ? 12 : 14,
            15,
          ),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFF3FBFD), Color(0xFFDDF3F7)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppTheme.outlineBorder.withValues(alpha: 0.9),
            ),
            boxShadow: AppTheme.softCardShadow,
          ),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.text,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    if (actionLabel != null && onActionTap != null) ...[
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: onActionTap,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryDark,
                          foregroundColor: Colors.white,
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: Text(actionLabel!),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: imgWidth,
                height: imgWidth * 0.95,
                child: Image.asset(
                  assetPath,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.verified_user_rounded,
                    size: 56,
                    color: AppTheme.primary,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
