import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets/atmospheric_background.dart';
import '../../core/widgets/circle_action_button.dart';
import '../../core/widgets/pharma_illustrations.dart';
import '../auth/login.dart';
import '../auth/providers/auth_provider.dart';
import '../home/main_nav_wrapper.dart';
import '../profile/providers/profile_notifier.dart';

class Splash extends StatefulWidget {
  const Splash({super.key});

  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with TickerProviderStateMixin {
  late final AnimationController _entranceCtrl;
  late final AnimationController _pulseCtrl;

  late final Animation<double> _logoScale;
  late final Animation<double> _logoFade;
  late final Animation<double> _textSlide;
  late final Animation<double> _textFade;
  late final Animation<double> _badgeSlide;
  late final Animation<double> _badgeFade;
  late final Animation<double> _loaderFade;

  @override
  void initState() {
    super.initState();

    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );

    _logoScale = CurvedAnimation(
      parent: _entranceCtrl,
      curve: const Interval(0.0, 0.55, curve: Curves.easeOutBack),
    );

    _logoFade = CurvedAnimation(
      parent: _entranceCtrl,
      curve: const Interval(0.0, 0.40, curve: Curves.easeIn),
    );

    _textSlide = Tween<double>(begin: 22.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _entranceCtrl,
        curve: const Interval(0.32, 0.72, curve: Curves.easeOutCubic),
      ),
    );

    _textFade = CurvedAnimation(
      parent: _entranceCtrl,
      curve: const Interval(0.32, 0.68, curve: Curves.easeIn),
    );

    _badgeSlide = Tween<double>(begin: 18.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _entranceCtrl,
        curve: const Interval(0.48, 0.85, curve: Curves.easeOutCubic),
      ),
    );

    _badgeFade = CurvedAnimation(
      parent: _entranceCtrl,
      curve: const Interval(0.48, 0.82, curve: Curves.easeIn),
    );

    _loaderFade = CurvedAnimation(
      parent: _entranceCtrl,
      curve: const Interval(0.65, 0.95, curve: Curves.easeIn),
    );

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    _entranceCtrl.forward();

    Future.delayed(const Duration(milliseconds: 2000), () {
      if (!mounted) return;
      bool isAuth = false;
      String name = 'User';
      String phone = '';
      String email = '';
      try {
        final auth = context.read<AuthProvider>();
        isAuth = auth.isAuthenticated;
        final profile = context.read<ProfileNotifier>();
        name = profile.name.isNotEmpty ? profile.name : 'User';
        phone = profile.phoneNumber;
        email = profile.email;
      } catch (_) {}

      final destination = isAuth
          ? MainNavWrapper(
              name: name,
              phoneNumber: phone,
              email: email,
            )
          : const Login();

      Navigator.pushReplacement(
        context,
        PageRouteBuilder(
          pageBuilder: (_, a, _) => destination,
          transitionsBuilder: (_, a, _, child) =>
              FadeTransition(opacity: a, child: child),
          transitionDuration: const Duration(milliseconds: 400),
        ),
      );
    });
  }

  @override
  void dispose() {
    _entranceCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final bagSize = (screenSize.shortestSide * 0.42).clamp(112.0, 190.0);
    final hPad = AppTheme.horizontalPadding(context);
    final isShort = screenSize.height < 640;

    return Scaffold(
      backgroundColor: const Color(0xFFF6FCFD),
      body: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFFEEF9FB),
                  Color(0xFFF8FCFD),
                  Color(0xFFF3FAFC),
                ],
              ),
            ),
          ),
          const SplashWaveBackdrop(),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _buildHeroBag(bagSize),
                    SizedBox(height: isShort ? 12 : 18),
                    _buildBrandTitle(),
                    SizedBox(height: isShort ? 16 : 24),
                    _buildTrustAndEstimateCards(),
                    SizedBox(height: isShort ? 22 : 34),
                    _buildProgressLoader(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroBag(double bagSize) {
    return AnimatedBuilder(
      animation: Listenable.merge([_entranceCtrl, _pulseCtrl]),
      builder: (context, child) {
        final floatOffset = math.sin(_pulseCtrl.value * math.pi * 2) * 3.5;
        return Opacity(
          opacity: _logoFade.value,
          child: Transform.translate(
            offset: Offset(0, floatOffset),
            child: Transform.scale(
              scale: _logoScale.value,
              child: child,
            ),
          ),
        );
      },
      child: MedicalBagIllustration(size: bagSize),
    );
  }

  Widget _buildBrandTitle() {
    return AnimatedBuilder(
      animation: _entranceCtrl,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, _textSlide.value),
          child: Opacity(
            opacity: _textFade.value,
            child: child,
          ),
        );
      },
      child: const Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: TwoToneBrandTitle(fontSize: 31, showIconBadge: false),
          ),
          SizedBox(height: 8),
          Text(
            'Your medicines, delivered fast.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: AppTheme.mutedText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrustAndEstimateCards() {
    return AnimatedBuilder(
      animation: _entranceCtrl,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, _badgeSlide.value),
          child: Opacity(
            opacity: _badgeFade.value,
            child: child,
          ),
        );
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          children: [
            // Trust highlights pill bar (stacks cleanly on ultra-narrow or large text)
            LayoutBuilder(
              builder: (context, constraints) {
                final textScale = AppTheme.textScale(context);
                final useWrap = constraints.maxWidth < 295 || textScale > 1.25;
                const items = [
                  _TrustPillItem(
                    icon: Icons.bolt_rounded,
                    label: 'Fast Delivery',
                  ),
                  _TrustPillItem(
                    icon: Icons.verified_user_rounded,
                    label: 'Genuine Meds',
                  ),
                  _TrustPillItem(
                    icon: Icons.lock_rounded,
                    label: 'Secure & Safe',
                  ),
                ];
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppTheme.outlineBorder.withValues(alpha: 0.75),
                    ),
                    boxShadow: AppTheme.softCardShadow,
                  ),
                  child: useWrap
                      ? Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 14,
                          runSpacing: 8,
                          children: items,
                        )
                      : IntrinsicHeight(
                          child: Row(
                            children: [
                              Expanded(child: items[0]),
                              VerticalDivider(
                                width: 10,
                                thickness: 1,
                                color: AppTheme.outlineBorder
                                    .withValues(alpha: 0.8),
                              ),
                              Expanded(child: items[1]),
                              VerticalDivider(
                                width: 10,
                                thickness: 1,
                                color: AppTheme.outlineBorder
                                    .withValues(alpha: 0.8),
                              ),
                              Expanded(child: items[2]),
                            ],
                          ),
                        ),
                );
              },
            ),
            const SizedBox(height: 16),

            // Soft teal delivery estimate pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFE7F6F9),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppTheme.primary.withValues(alpha: 0.14),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: AppTheme.primary,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.moped_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Delivery estimate\nshown at checkout',
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primaryDark,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppTheme.primaryDark,
                    size: 22,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressLoader() {
    return FadeTransition(
      opacity: _loaderFade,
      child: Column(
        children: [
          Container(
            width: 170,
            height: 5,
            decoration: BoxDecoration(
              color: const Color(0xFFDCECEF),
              borderRadius: BorderRadius.circular(4),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: AnimatedBuilder(
                animation: _entranceCtrl,
                builder: (context, _) {
                  final fill = (0.35 + (_entranceCtrl.value * 0.65)).clamp(0.0, 1.0);
                  return FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: fill,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0EA5B7), AppTheme.primary],
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Preparing your healthcare store...',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: AppTheme.mutedText,
            ),
          ),
        ],
      ),
    );
  }
}

class _TrustPillItem extends StatelessWidget {
  final IconData icon;
  final String label;

  const _TrustPillItem({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: const BoxDecoration(
            color: AppTheme.primary,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 11, color: Colors.white),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppTheme.text,
            ),
          ),
        ),
      ],
    );
  }
}
