import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:pharmacustomer_app/core/errors/failures.dart';
import 'package:pharmacustomer_app/core/models/cart_item.dart';
import 'package:pharmacustomer_app/core/services/api_service.dart';
import 'package:pharmacustomer_app/core/storage/key_value_store.dart';
import 'package:pharmacustomer_app/features/cart/models/cart_snapshot.dart';
import 'package:pharmacustomer_app/features/cart/order_placed.dart';
import 'package:pharmacustomer_app/features/cart/payment_processing.dart';
import 'package:pharmacustomer_app/features/cart/providers/cart_notifier.dart';
import 'package:pharmacustomer_app/features/cart/repositories/cart_repository.dart';
import 'package:pharmacustomer_app/features/orders/order_history.dart';
import 'package:pharmacustomer_app/features/orders/providers/orders_provider.dart';
import 'package:pharmacustomer_app/features/orders/repositories/orders_repository.dart';
import 'package:pharmacustomer_app/features/profile/providers/profile_notifier.dart';

Map<String, dynamic> _orderJson({
  String id = '6b13e601da4a8cacd159ba21',
  String orderCode = 'ORD-2026-0055',
  String status = 'PAYMENT_PENDING',
  String paymentStatus = 'PENDING',
  int totalPayablePaise = 14000,
}) =>
    {
      '_id': id,
      'orderCode': orderCode,
      'status': status,
      'paymentMethod': 'ONLINE',
      'paymentStatus': paymentStatus,
      'itemsTotalPaise': totalPayablePaise,
      'deliveryFeePaise': 0,
      'discountPaise': 0,
      'totalPayablePaise': totalPayablePaise,
      'deliveryOtp': '4821',
      'items': [
        {
          'medicine': '67a1b2c3d4e5f67890123001',
          'name': 'Paracetamol 650mg',
          'quantity': 2,
          'pricePaise': 7000,
          'mrpPaise': 7000,
          'lineTotalPaise': totalPayablePaise,
          'isPrescriptionRequired': false,
          'pack': 'Strip of 15',
        },
      ],
      'createdAt': '2026-12-05T10:29:13.258Z',
    };

Map<String, dynamic> _initiateJson({
  String orderId = '6b13e601da4a8cacd159ba21',
  String orderCode = 'ORD-2026-0055',
  String paymentUrl = 'https://mercury-uat.phonepe.com/transact/pg?token=test_tok',
}) =>
    {
      'success': true,
      'data': {
        'paymentId': '67a1b2c3d4e5f67890123456',
        'merchantTransactionId': 'TXN-ORD-2026-0055-1-a1b2c3d4e5f67890',
        'orderId': orderId,
        'orderCode': orderCode,
        'paymentUrl': paymentUrl,
        'amountPaise': 14000,
        'currency': 'INR',
        'status': 'INITIATED',
      },
    };

Map<String, dynamic> _statusJson({
  String orderId = '6b13e601da4a8cacd159ba21',
  String orderCode = 'ORD-2026-0055',
  required String orderStatus,
  required String paymentStatus,
  required String transactionStatus,
  Map<String, dynamic>? instrument,
  Map<String, dynamic>? refund,
}) =>
    {
      'success': true,
      'data': {
        'orderId': orderId,
        'orderCode': orderCode,
        'orderStatus': orderStatus,
        'paymentStatus': paymentStatus,
        'transactionStatus': transactionStatus,
        'merchantTransactionId': 'TXN-ORD-2026-0055-1-a1b2c3d4e5f67890',
        'amountPaise': 14000,
        'instrument': instrument,
        'refund': refund,
        'createdAt': '2026-12-05T10:29:13.258Z',
        'updatedAt': '2026-12-05T10:30:10.112Z',
      },
    };

Widget _buildPaymentHarness({
  required OrdersProvider ordersProvider,
  required CartNotifier cartNotifier,
  required PaymentUrlLauncher urlLauncher,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<OrdersProvider>.value(value: ordersProvider),
      ChangeNotifierProvider<CartNotifier>.value(value: cartNotifier),
      ChangeNotifierProvider<ProfileNotifier>(create: (_) => ProfileNotifier()),
    ],
    child: MaterialApp(
      home: PaymentProcessing(
        amount: 140,
        method: 'UPI (PhonePe)',
        pollInterval: const Duration(milliseconds: 10),
        maxPollAttempts: 3,
        urlLauncher: urlLauncher,
      ),
    ),
  );
}

void main() {
  setUp(() {
    ApiService.setToken('test.jwt.token');
  });

  tearDown(() {
    ApiService.setToken(null);
    ApiService.setHttpClient(http.Client());
  });

  group('PhonePe v2 Payment API & Models', () {
    test('createPaymentAttemptKey produces valid unique UUID v4 keys', () {
      final regex = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      final k1 = ApiService.createPaymentAttemptKey();
      final k2 = ApiService.createPaymentAttemptKey();
      expect(regex.hasMatch(k1), isTrue);
      expect(regex.hasMatch(k2), isTrue);
      expect(k1, isNot(equals(k2)));
    });

    test('isTrustedPaymentRedirectUrl enforces whitelisted domains', () {
      expect(
        ApiService.isTrustedPaymentRedirectUrl('https://medplatform.in/payment-status'),
        isTrue,
      );
      expect(
        ApiService.isTrustedPaymentRedirectUrl('https://app.medplatform.in/payment-status'),
        isTrue,
      );
      expect(
        ApiService.isTrustedPaymentRedirectUrl('http://localhost:5173/payment-status'),
        isTrue,
      );
      expect(
        ApiService.isTrustedPaymentRedirectUrl('http://127.0.0.1:8080/payment-status'),
        isTrue,
      );
      expect(
        ApiService.isTrustedPaymentRedirectUrl('https://evilmedplatform.in/payment-status'),
        isFalse,
      );
      expect(
        ApiService.isTrustedPaymentRedirectUrl('https://evil.example/cb'),
        isFalse,
      );
      expect(
        ApiService.isTrustedPaymentRedirectUrl('javascript:alert(1)'),
        isFalse,
      );
    });

    test('initiatePayment validates inputs, omits amount, and sends idempotencyKey in body', () async {
      await expectLater(
        () => ApiService.initiatePayment(
          orderIdOrCode: 'ORD-2026-0055',
          idempotencyKey: 'bad',
        ),
        throwsA(isA<ValidationFailure>()),
      );

      await expectLater(
        () => ApiService.initiatePayment(
          orderIdOrCode: 'ORD-2026-0055',
          idempotencyKey: ApiService.createPaymentAttemptKey(),
          redirectUrl: 'https://evil.com/callback',
        ),
        throwsA(isA<ValidationFailure>()),
      );

      late Map<String, String> capturedHeaders;
      late Map<String, dynamic> capturedBody;
      ApiService.setHttpClient(
        MockClient((req) async {
          capturedHeaders = req.headers;
          capturedBody = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(jsonEncode(_initiateJson()), 201);
        }),
      );

      final key = ApiService.createPaymentAttemptKey();
      final res = await ApiService.initiatePayment(
        orderIdOrCode: 'ORD-2026-0055',
        idempotencyKey: key,
      );

      expect(capturedHeaders.containsKey('Idempotency-Key'), isFalse);
      expect(capturedHeaders['Authorization'], equals('Bearer test.jwt.token'));
      expect(capturedBody['orderId'], equals('ORD-2026-0055'));
      expect(capturedBody['idempotencyKey'], equals(key));
      expect(capturedBody.containsKey('amount'), isFalse);
      expect(capturedBody.containsKey('amountPaise'), isFalse);
      expect(capturedBody.containsKey('totalPayablePaise'), isFalse);
      expect(res['paymentUrl'], contains('phonepe.com'));
    });

    test('maps 409 to ConflictFailure and 401/403 to AuthFailure with statusCode', () async {
      ApiService.setHttpClient(
        MockClient((_) async => http.Response(
              jsonEncode({'success': false, 'message': 'Active attempt exists'}),
              409,
            )),
      );
      await expectLater(
        () => ApiService.initiatePayment(
          orderIdOrCode: 'ORD-2026-0055',
          idempotencyKey: ApiService.createPaymentAttemptKey(),
        ),
        throwsA(isA<ConflictFailure>()),
      );

      ApiService.setHttpClient(
        MockClient((_) async => http.Response(
              jsonEncode({'error': {'message': 'Order belongs to another customer'}}),
              403,
            )),
      );
      await expectLater(
        () => ApiService.getPaymentStatus('ORD-2026-0055'),
        throwsA(isA<AuthFailure>().having((e) => e.statusCode, 'statusCode', 403)),
      );
    });

    test('PaymentStatusResult & OrdersProvider sync payment and refund states', () async {
      final paid = PaymentStatusResult.fromJson(_statusJson(
        orderStatus: 'ORDER_PLACED',
        paymentStatus: 'PAID',
        transactionStatus: 'COMPLETED',
        instrument: {'type': 'UPI', 'vpa': 'customer@ybl'},
      ));
      expect(paid.isCompleted, isTrue);
      expect(paid.isPending, isFalse);
      expect(paid.instrument?.displayLabel, equals('UPI • customer@ybl'));

      // Never mark paid unless both transactionStatus == COMPLETED and paymentStatus == PAID
      final mismatch = PaymentStatusResult.fromJson(_statusJson(
        orderStatus: 'PAYMENT_PENDING',
        paymentStatus: 'PENDING',
        transactionStatus: 'COMPLETED',
      ));
      expect(mismatch.isCompleted, isFalse);

      final store = InMemoryKeyValueStore();
      final repo = OrdersRepository(store: store);
      final provider = OrdersProvider(repo, [
        OrderModel.fromJson(_orderJson(status: 'CANCELLED', paymentStatus: 'REFUND_PENDING')),
      ]);

      ApiService.setHttpClient(
        MockClient((req) async {
          return http.Response(
            jsonEncode(_statusJson(
              orderStatus: 'REFUNDED',
              paymentStatus: 'REFUNDED',
              transactionStatus: 'REFUNDED',
              refund: {'merchantRefundId': 'REF-9911', 'amountPaise': 14000},
            )),
            200,
          );
        }),
      );

      final synced = await provider.refreshPaymentStatus('ORD-2026-0055');
      expect(synced?.isRefunded, isTrue);
      expect(synced?.refund?.merchantRefundId, equals('REF-9911'));
      expect(provider.orders.first.status, equals(OrderStatus.REFUNDED));
      expect(provider.orders.first.merchantRefundId, equals('REF-9911'));
      expect(provider.orders.first.refundAmountPaise, equals(14000));
    });
  });

  group('PaymentProcessing PhonePe v2 Flow', () {
    testWidgets('places order, launches PhonePe URL, polls on resume, navigates to OrderPlaced',
        (tester) async {
      var statusCalls = 0;
      Uri? launchedUri;
      final store = InMemoryKeyValueStore();
      final ordersProvider = OrdersProvider(OrdersRepository(store: store));
      final cartNotifier = CartNotifier(
        CartRepository(store: InMemoryKeyValueStore()),
        CartSnapshot(lines: [
          CartItem(id: 'med1', name: 'Paracetamol 650mg', pack: 'Strip of 15', price: 70, quantity: 2),
        ]),
      );

      ApiService.setHttpClient(
        MockClient((req) async {
          if (req.url.path.endsWith('/orders') && req.method == 'POST') {
            return http.Response(jsonEncode({'data': _orderJson()}), 201);
          }
          if (req.url.path.endsWith('/payments/initiate')) {
            return http.Response(jsonEncode(_initiateJson()), 201);
          }
          if (req.url.path.contains('/payments/status/')) {
            statusCalls++;
            if (statusCalls == 1) {
              return http.Response(
                jsonEncode(_statusJson(
                  orderStatus: 'PAYMENT_PENDING',
                  paymentStatus: 'PENDING',
                  transactionStatus: 'PENDING',
                )),
                200,
              );
            }
            return http.Response(
              jsonEncode(_statusJson(
                orderStatus: 'ORDER_PLACED',
                paymentStatus: 'PAID',
                transactionStatus: 'COMPLETED',
                instrument: {'type': 'UPI', 'vpa': 'customer@ybl'},
              )),
              200,
            );
          }
          if (req.url.path.endsWith('/cart') && req.method == 'DELETE') {
            return http.Response('', 404);
          }
          if (req.url.path.contains('/orders/')) {
            return http.Response(
              jsonEncode({'data': _orderJson(status: 'ORDER_PLACED', paymentStatus: 'PAID')}),
              200,
            );
          }
          return http.Response('{}', 200);
        }),
      );

      await tester.pumpWidget(_buildPaymentHarness(
        ordersProvider: ordersProvider,
        cartNotifier: cartNotifier,
        urlLauncher: (uri) async {
          launchedUri = uri;
          return true;
        },
      ));
      await tester.pump();
      await tester.pump();

      expect(launchedUri.toString(), contains('mercury-uat.phonepe.com'));
      expect(find.text('Complete Payment in PhonePe'), findsOneWidget);
      expect(cartNotifier.items, isEmpty);

      // Simulate returning from PhonePe / UPI app.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(statusCalls, equals(2));
      expect(find.byType(OrderPlaced), findsOneWidget);
      expect(find.text('Order Confirmed!'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('PAID'), 200);
      expect(find.text('PAID'), findsOneWidget);
      expect(find.textContaining('UPI • customer@ybl'), findsOneWidget);
    });

    testWidgets('reuses EXACT SAME Idempotency-Key after 503 outage and rotates key after FAILED',
        (tester) async {
      final initiateKeys = <String>[];
      var initiateCall = 0;
      var statusMode = 'NOT_FOUND';
      final store = InMemoryKeyValueStore();
      final ordersProvider = OrdersProvider(OrdersRepository(store: store));
      final cartNotifier = CartNotifier(
        CartRepository(store: InMemoryKeyValueStore()),
        CartSnapshot(lines: [
          CartItem(id: 'med1', name: 'Paracetamol 650mg', pack: 'Strip of 15', price: 70, quantity: 2),
        ]),
      );

      ApiService.setHttpClient(
        MockClient((req) async {
          if (req.url.path.endsWith('/orders') && req.method == 'POST') {
            return http.Response(jsonEncode({'data': _orderJson()}), 201);
          }
          if (req.url.path.endsWith('/payments/initiate')) {
            initiateCall++;
            final bodyMap = jsonDecode(req.body) as Map<String, dynamic>;
            initiateKeys.add(bodyMap['idempotencyKey']?.toString() ?? '');
            if (initiateCall == 1) {
              return http.Response(
                jsonEncode({'message': 'PhonePe gateway unavailable'}),
                503,
              );
            }
            return http.Response(jsonEncode(_initiateJson()), 200);
          }
          if (req.url.path.contains('/payments/status/')) {
            if (statusMode == 'NOT_FOUND') {
              return http.Response(jsonEncode({'message': 'No transaction yet'}), 404);
            }
            if (statusMode == 'FAILED') {
              return http.Response(
                jsonEncode(_statusJson(
                  orderStatus: 'PAYMENT_PENDING',
                  paymentStatus: 'PENDING',
                  transactionStatus: 'FAILED',
                )),
                200,
              );
            }
            return http.Response(
              jsonEncode(_statusJson(
                orderStatus: 'ORDER_PLACED',
                paymentStatus: 'PAID',
                transactionStatus: 'COMPLETED',
              )),
              200,
            );
          }
          if (req.url.path.endsWith('/cart') && req.method == 'DELETE') {
            return http.Response('', 404);
          }
          return http.Response(jsonEncode({'data': _orderJson(status: 'ORDER_PLACED', paymentStatus: 'PAID')}), 200);
        }),
      );

      await tester.pumpWidget(_buildPaymentHarness(
        ordersProvider: ordersProvider,
        cartNotifier: cartNotifier,
        urlLauncher: (_) async => true,
      ));
      await tester.pumpAndSettle();

      // First attempt failed with 503 -> Retry Payment button should be visible.
      expect(initiateKeys.length, equals(1));
      expect(find.text('Retry Payment'), findsOneWidget);

      // Tap Retry Payment -> MUST reuse exact same Idempotency-Key.
      await tester.tap(find.text('Retry Payment'));
      await tester.pumpAndSettle();

      expect(initiateKeys.length, equals(2));
      expect(initiateKeys[1], equals(initiateKeys[0]));
      expect(find.text('Complete Payment in PhonePe'), findsOneWidget);

      // Now simulate returned status == FAILED.
      statusMode = 'FAILED';
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.text('Payment Failed'), findsOneWidget);
      expect(find.text('Retry Payment'), findsOneWidget);

      // Tap Retry Payment after FAILED -> MUST generate a BRAND NEW Idempotency-Key.
      statusMode = 'COMPLETED';
      await tester.tap(find.text('Retry Payment'));
      await tester.pumpAndSettle();

      expect(initiateKeys.length, equals(3));
      expect(initiateKeys[2], isNot(equals(initiateKeys[0])));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(find.byType(OrderPlaced), findsOneWidget);
    });

    testWidgets('409 Conflict recovers by checking /status/:orderId without generating duplicate key',
        (tester) async {
      final store = InMemoryKeyValueStore();
      final ordersProvider = OrdersProvider(OrdersRepository(store: store));
      final cartNotifier = CartNotifier(
        CartRepository(store: InMemoryKeyValueStore()),
        CartSnapshot(lines: [
          CartItem(id: 'med1', name: 'Paracetamol 650mg', pack: 'Strip of 15', price: 70, quantity: 2),
        ]),
      );

      ApiService.setHttpClient(
        MockClient((req) async {
          if (req.url.path.endsWith('/orders') && req.method == 'POST') {
            return http.Response(jsonEncode({'data': _orderJson()}), 201);
          }
          if (req.url.path.endsWith('/payments/initiate')) {
            return http.Response(
              jsonEncode({'message': 'Order already paid'}),
              409,
            );
          }
          if (req.url.path.contains('/payments/status/')) {
            return http.Response(
              jsonEncode(_statusJson(
                orderStatus: 'ORDER_PLACED',
                paymentStatus: 'PAID',
                transactionStatus: 'COMPLETED',
              )),
              200,
            );
          }
          if (req.url.path.endsWith('/cart') && req.method == 'DELETE') {
            return http.Response('', 404);
          }
          return http.Response(jsonEncode({'data': _orderJson(status: 'ORDER_PLACED', paymentStatus: 'PAID')}), 200);
        }),
      );

      await tester.pumpWidget(_buildPaymentHarness(
        ordersProvider: ordersProvider,
        cartNotifier: cartNotifier,
        urlLauncher: (_) async => true,
      ));
      await tester.pumpAndSettle();

      expect(find.byType(OrderPlaced), findsOneWidget);
      expect(find.text('Order Confirmed!'), findsOneWidget);
    });

    testWidgets('resumes existing PAYMENT_PENDING order without creating duplicate order',
        (tester) async {
      var orderPostCalls = 0;
      final store = InMemoryKeyValueStore();
      final pendingOrder = OrderModel.fromJson(_orderJson());
      final ordersProvider = OrdersProvider(OrdersRepository(store: store), [pendingOrder]);
      final cartNotifier = CartNotifier(CartRepository(store: InMemoryKeyValueStore()));

      ApiService.setHttpClient(
        MockClient((req) async {
          if (req.url.path.endsWith('/orders') && req.method == 'POST') {
            orderPostCalls++;
            return http.Response(jsonEncode({'data': _orderJson()}), 201);
          }
          if (req.url.path.contains('/payments/status/')) {
            return http.Response(
              jsonEncode(_statusJson(
                orderStatus: 'ORDER_PLACED',
                paymentStatus: 'PAID',
                transactionStatus: 'COMPLETED',
                instrument: {'type': 'UPI', 'vpa': 'user@okaxis'},
              )),
              200,
            );
          }
          return http.Response(
            jsonEncode({'data': _orderJson(status: 'ORDER_PLACED', paymentStatus: 'PAID')}),
            200,
          );
        }),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<OrdersProvider>.value(value: ordersProvider),
            ChangeNotifierProvider<CartNotifier>.value(value: cartNotifier),
            ChangeNotifierProvider<ProfileNotifier>(create: (_) => ProfileNotifier()),
          ],
          child: MaterialApp(
            home: PaymentProcessing(
              amount: 140,
              method: 'ONLINE',
              existingOrder: pendingOrder,
              pollInterval: const Duration(milliseconds: 10),
              maxPollAttempts: 3,
              urlLauncher: (_) async => true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(orderPostCalls, equals(0));
      expect(find.byType(OrderPlaced), findsOneWidget);
      expect(find.text('Order Confirmed!'), findsOneWidget);
    });

    testWidgets('OrderHistory shows Pay / Verify for pending and refund summary for refunded orders',
        (tester) async {
      final store = InMemoryKeyValueStore();
      final ordersProvider = OrdersProvider(OrdersRepository(store: store), [
        OrderModel.fromJson(_orderJson(
          id: '6b13e601da4a8cacd159ba21',
          orderCode: 'ORD-2026-0055',
          status: 'PAYMENT_PENDING',
          paymentStatus: 'PENDING',
        )),
        OrderModel.fromJson({
          ..._orderJson(
            id: '6b13e601da4a8cacd159ba22',
            orderCode: 'ORD-2026-0056',
            status: 'REFUNDED',
            paymentStatus: 'REFUNDED',
          ),
          'refund': {'merchantRefundId': 'REF-8822', 'amountPaise': 14000},
        }),
      ]);
      final cartNotifier = CartNotifier(CartRepository(store: InMemoryKeyValueStore()));

      ApiService.setHttpClient(
        MockClient((req) async {
          if (req.url.path.endsWith('/orders')) {
            return http.Response(
              jsonEncode({
                'data': [
                  _orderJson(
                    id: '6b13e601da4a8cacd159ba21',
                    orderCode: 'ORD-2026-0055',
                    status: 'PAYMENT_PENDING',
                    paymentStatus: 'PENDING',
                  ),
                  {
                    ..._orderJson(
                      id: '6b13e601da4a8cacd159ba22',
                      orderCode: 'ORD-2026-0056',
                      status: 'REFUNDED',
                      paymentStatus: 'REFUNDED',
                    ),
                    'refund': {'merchantRefundId': 'REF-8822', 'amountPaise': 14000},
                  },
                ],
              }),
              200,
            );
          }
          return http.Response('{}', 200);
        }),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<OrdersProvider>.value(value: ordersProvider),
            ChangeNotifierProvider<CartNotifier>.value(value: cartNotifier),
            ChangeNotifierProvider<ProfileNotifier>(create: (_) => ProfileNotifier()),
          ],
          child: const MaterialApp(
            home: OrderHistory(isActiveTab: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pay / Verify'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('Refund completed'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('Refund completed · Ref REF-8822'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('PaymentProcessing renders without RenderFlex overflow on narrow viewports',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final store = InMemoryKeyValueStore();
      final pendingOrder = OrderModel.fromJson(_orderJson(
        orderCode: 'ORD-2026-0055-LONG-CODE',
      ));
      final ordersProvider = OrdersProvider(OrdersRepository(store: store), [pendingOrder]);
      final cartNotifier = CartNotifier(CartRepository(store: InMemoryKeyValueStore()));

      ApiService.setHttpClient(
        MockClient((req) async {
          if (req.url.path.contains('/payments/status/')) {
            return http.Response(
              jsonEncode(_statusJson(
                orderStatus: 'PAYMENT_PENDING',
                paymentStatus: 'PENDING',
                transactionStatus: 'INITIATED',
              )),
              200,
            );
          }
          if (req.url.path.endsWith('/payments/initiate')) {
            return http.Response(jsonEncode(_initiateJson()), 201);
          }
          return http.Response('{}', 200);
        }),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<OrdersProvider>.value(value: ordersProvider),
            ChangeNotifierProvider<CartNotifier>.value(value: cartNotifier),
            ChangeNotifierProvider<ProfileNotifier>(create: (_) => ProfileNotifier()),
          ],
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.15),
              ),
              child: child!,
            ),
            home: PaymentProcessing(
              amount: 14000,
              method: 'UPI (PhonePe)',
              existingOrder: pendingOrder,
              pollInterval: const Duration(milliseconds: 5),
              maxPollAttempts: 1,
              urlLauncher: (_) async => true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Confirming Payment…'), findsOneWidget);
    });
  });
}
