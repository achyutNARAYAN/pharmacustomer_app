import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../core/theme.dart';
import '../features/cart/payment_processing.dart';
import '../features/onboarding/splash.dart';

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    final uri = kIsWeb ? Uri.base : null;
    final returnOrderId = uri?.path == '/order-confirmation'
        ? uri?.queryParameters['orderId']
        : null;
    return MaterialApp(
      title: 'PharmaCustomer',
      theme: AppTheme.lightTheme,
      home: returnOrderId != null && returnOrderId.trim().isNotEmpty
          ? PaymentReturnConfirmation(orderId: returnOrderId.trim())
          : const Splash(),
      debugShowCheckedModeBanner: false,
    );
  }
}
