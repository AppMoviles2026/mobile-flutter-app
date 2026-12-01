import 'dart:async';
import 'dart:convert';

import 'package:collabpro/core/application/private_store.dart';
import 'package:collabpro/core/domain/failure.dart';
import 'package:collabpro/core/infrastructure/api.dart';
import 'package:collabpro/features/billing/application/billing_commands.dart';
import 'package:collabpro/features/billing/application/paypal_links.dart';
import 'package:collabpro/features/billing/infrastructure/remote_billing.dart';
import 'package:collabpro/features/billing/presentation/sandbox_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class BillingMemoryStore implements PrivateStore {
  final values = <String, String>{};
  int writes = 0;
  int? failWrite;
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }

  @override
  Future<void> write(String key, String value) async {
    writes++;
    if (writes == failWrite) throw StateError('Storage unavailable');
    values[key] = value;
  }
}

final expiry = DateTime.utc(2099);
http.Response response(Object value, [int status = 200]) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
Map<String, Object?> subscription({
  String status = 'APPROVAL_PENDING',
  String id = 'subscription',
  String plan = 'plan',
  String method = 'method',
}) => {
  'subscriptionId': status == 'NONE' ? null : id,
  'planId': status == 'NONE' ? null : plan,
  'methodId': method,
  'planName': 'Plan Pro',
  'amount': 49.90,
  'currency': 'USD',
  'version': 5,
  'status': status,
  'benefitsActive': status == 'ACTIVE',
  'benefits': ['Reportes'],
  'approvalUrl': status == 'APPROVAL_PENDING'
      ? 'https://www.sandbox.paypal.com/approve'
      : null,
  'consentExpiresAt': '2090-01-01T00:00:00Z',
  'paidThrough': '2028-02-01T00:00:00Z',
  'lastCheckedAt': '2028-01-01T00:00:00Z',
  'providerStatus': 'ACTIVE',
  'provider': 'PAYPAL',
  'environment': 'SANDBOX',
};
Map<String, Object?> compensation({
  String status = 'ELIGIBLE',
  bool funded = false,
  bool paid = false,
  int version = 7,
  int incidents = 0,
}) => {
  'compensationId': 'compensation',
  'collaborationId': 'collaboration',
  'agreementId': 'agreement',
  'type': 'MONETARY',
  'amount': 120,
  'currency': 'USD',
  'description': 'Video promocional',
  'status': status,
  'version': version,
  'paymentApplicable': true,
  'eligible': true,
  'openIncidentCount': incidents,
  'wasPaid': paid,
  'fundedAt': funded ? '2028-01-01T10:00:00Z' : null,
  'paidAt': paid ? '2028-01-02T12:00:00Z' : null,
  'fundingStatus': funded ? 'CAPTURED' : 'APPROVAL_PENDING',
  'payoutStatus': paid ? 'SUCCEEDED' : 'PENDING',
  'availableActions': incidents > 0 || paid
      ? []
      : ['INITIATE_PAYMENT', 'CONFIRM_FUNDING'],
  'approvalUrl': 'https://www.sandbox.paypal.com/checkout',
  'provider': 'PAYPAL',
  'environment': 'SANDBOX',
};
Map<String, Object?> authorization({String status = 'PENDING_APPROVAL'}) => {
  'authorizationId': 'authorization',
  'status': status,
  'purpose': 'PAYMENT',
  'version': 2,
  'approvalUrl': status == 'PENDING_APPROVAL'
      ? 'https://www.sandbox.paypal.com/link'
      : null,
  'expiresAt': '2090-01-01T00:00:00Z',
  'provider': 'PAYPAL',
  'environment': 'SANDBOX',
};
Map<String, Object?> method({
  String id = 'method',
  String purpose = 'PAYMENT',
  String status = 'ACTIVE',
}) => {
  'methodId': id,
  'purpose': purpose,
  'status': status,
  'version': 3,
  'maskedLabel': 'PayPal $id',
  'linkedAt': '2028-01-01T09:00:00Z',
  'provider': 'PAYPAL',
  'environment': 'SANDBOX',
};
Map<String, Object?> page(List<Object> items, {int index = 0, int total = 1}) =>
    {'items': items, 'total': total, 'page': index, 'size': 10};
RemoteBilling remote(http.Client client) => RemoteBilling(
  Api(Uri.parse('https://example.test/api/v1/'), client),
  'token',
  'brand',
);
BillingCommands commands(
  http.Client client,
  BillingMemoryStore store, {
  bool Function()? active,
  bool brand = true,
  String owner = 'brand',
  DateTime? until,
}) => BillingCommands(
  remote(client),
  store,
  owner,
  until ?? expiry,
  brand: brand,
  isActive: active ?? () => true,
);
PendingBillingCommand command(BillingAction action) => PendingBillingCommand(
  action,
  [BillingAction.link, BillingAction.subscribe].contains(action)
      ? 'brand'
      : 'collaboration',
  plan: action == BillingAction.subscribe ? 'plan' : null,
  method: [BillingAction.fund, BillingAction.subscribe].contains(action)
      ? 'method'
      : null,
  version: [BillingAction.fund, BillingAction.confirm].contains(action)
      ? 7
      : null,
);
Object outcome(BillingAction action) => switch (action) {
  BillingAction.link => authorization(),
  BillingAction.subscribe => subscription(),
  BillingAction.fund ||
  BillingAction.confirm => compensation(funded: true, version: 8),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final action in BillingAction.values) {
    test(
      '$action survives recreation and retries the identical financial payload',
      () async {
        final store = BillingMemoryStore();
        final requests = <String>[];
        var failed = true;
        final client = MockClient((request) async {
          expect(store.values.values.single, contains('requestId'));
          expect(request.headers['authorization'], 'Bearer token');
          requests.add(request.body);
          if (failed) throw http.ClientException('Connection lost');
          return response(outcome(action));
        });
        addTearDown(client.close);
        final first = commands(client, store);
        final intent = command(action);
        await expectLater(first.start(intent), throwsA(isA<Failure>()));
        expect(first.pending!.requestId, intent.requestId);
        final restored = commands(client, store);
        await restored.restore();
        expect(restored.pending!.toJson(), intent.toJson());
        failed = false;
        await restored.retry();
        expect(requests, hasLength(2));
        expect(requests[0], requests[1]);
        expect(restored.pending, isNull);
        final reloaded = commands(client, store);
        await reloaded.restore();
        expect(reloaded.pending, isNull);
      },
    );
  }
  for (final status in [408, 429, 500, 503]) {
    test('HTTP $status preserves the uncertain command', () async {
      final client = MockClient(
        (_) async => response({'message': 'Error'}, status),
      );
      addTearDown(client.close);
      final journal = commands(client, BillingMemoryStore());
      final intent = command(BillingAction.fund);
      await expectLater(journal.start(intent), throwsA(isA<Failure>()));
      expect(journal.pending!.requestId, intent.requestId);
    });
  }
  for (final status in [400, 403, 409, 422]) {
    test('HTTP $status ends a definitively rejected attempt', () async {
      final client = MockClient(
        (_) async => response({'message': 'Rejected'}, status),
      );
      addTearDown(client.close);
      final store = BillingMemoryStore();
      final journal = commands(client, store);
      await expectLater(
        journal.start(command(BillingAction.fund)),
        throwsA(isA<Failure>()),
      );
      expect(journal.pending, isNull);
      final next = commands(client, store);
      await next.restore();
      expect(next.pending, isNull);
    });
  }
  test(
    'provider not configured is definitive even when returned as 503',
    () async {
      final client = MockClient(
        (_) async => response({
          'message': 'Missing configuration',
          'code': 'PROVIDER_NOT_CONFIGURED',
        }, 503),
      );
      addTearDown(client.close);
      final journal = commands(client, BillingMemoryStore());
      await expectLater(
        journal.start(command(BillingAction.subscribe)),
        throwsA(isA<Failure>()),
      );
      expect(journal.pending, isNull);
    },
  );
  test('successful HTTP with malformed data retains the command', () async {
    final client = MockClient((_) async => http.Response('invalid', 201));
    addTearDown(client.close);
    final journal = commands(client, BillingMemoryStore());
    await expectLater(
      journal.start(command(BillingAction.confirm)),
      throwsA(isA<Failure>()),
    );
    expect(journal.pending, isNotNull);
  });
  test('no request is sent before a durable command is saved', () async {
    var posts = 0;
    final store = BillingMemoryStore()..failWrite = 1;
    final client = MockClient((_) async {
      posts++;
      return response(subscription());
    });
    addTearDown(client.close);
    final journal = commands(client, store);
    final intent = command(BillingAction.subscribe);
    await expectLater(journal.start(intent), throwsStateError);
    expect(posts, 0);
    expect(journal.pending!.requestId, intent.requestId);
    store.failWrite = null;
    await journal.retry();
    expect(posts, 1);
  });
  test('failed local completion after a successful POST retries with the old request ID', () async {
    final ids = <String>[];
    final store = BillingMemoryStore()..failWrite = 2;
    final client = MockClient((request) async {
      ids.add((jsonDecode(request.body) as Map)['requestId'] as String);
      return response(compensation(funded: true));
    });
    addTearDown(client.close);
    final journal = commands(client, store);
    await expectLater(
      journal.start(command(BillingAction.confirm)),
      throwsStateError,
    );
    final restored = commands(client, store);
    await restored.restore();
    store.failWrite = null;
    await restored.retry();
    expect(ids.toSet(), hasLength(1));
    expect(ids, hasLength(2));
  });
  test('unknown subscription status can be consulted without clearing the original intent', () async {
    var posts = 0, gets = 0;
    final client = MockClient((request) async {
      if (request.method == 'POST') {
        posts++;
        return response({'message': 'lost'}, 500);
      }
      gets++;
      return response(subscription(status: 'ACTIVE', id: 'unrelated'));
    });
    addTearDown(client.close);
    final journal = commands(client, BillingMemoryStore());
    await expectLater(
      journal.start(command(BillingAction.subscribe)),
      throwsA(isA<Failure>()),
    );
    await journal.consultPending();
    expect(journal.pending, isNotNull);
    expect(posts, 1);
    expect(gets, 1);
    await expectLater(
      journal.start(command(BillingAction.subscribe)),
      throwsA(isA<Failure>()),
    );
    expect(posts, 1);
  });
  test('PREPARING retains its resource and can resolve by reading that exact resource', () async {
    var posts = 0;
    final client = MockClient((request) async {
      if (request.method == 'POST') {
        posts++;
        return response(subscription(status: 'PREPARING'));
      }
      expect(request.url.path, endsWith('/subscriptions/subscription'));
      return response(subscription());
    });
    addTearDown(client.close);
    final store = BillingMemoryStore();
    final journal = commands(client, store);
    await journal.start(command(BillingAction.subscribe));
    expect(journal.pending!.resource, 'subscription');
    final restored = commands(client, store);
    await restored.restore();
    await restored.consultPending();
    expect(restored.pending, isNull);
    expect(posts, 1);
  });
  test('method selection loads all pages and keeps only active company payment methods', () async {
    final indices = <int>[];
    final client = MockClient((request) async {
      final index = int.parse(request.url.queryParameters['page']!);
      indices.add(index);
      return response(
        index == 0
            ? page([
                method(id: 'payout', purpose: 'PAYOUT'),
                method(id: 'inactive', status: 'INACTIVE'),
              ], total: 11)
            : page([method(id: 'last-page')], index: 1, total: 11),
      );
    });
    addTearDown(client.close);
    final available = await commands(
      client,
      BillingMemoryStore(),
    ).usableMethods();
    expect(indices, [0, 1]);
    expect(available.single.id, 'last-page');
  });
  test('one in-flight financial operation cannot start a second one', () async {
    final wait = Completer<http.Response>();
    var posts = 0;
    final client = MockClient((_) {
      posts++;
      return wait.future;
    });
    addTearDown(client.close);
    final journal = commands(client, BillingMemoryStore());
    final first = journal.start(command(BillingAction.fund));
    await expectLater(
      journal.start(command(BillingAction.fund)),
      throwsA(isA<Failure>()),
    );
    wait.complete(response(compensation()));
    await first;
    expect(posts, 1);
  });
  test(
    'commands cannot cross owners, session expiry or late account changes',
    () async {
      var active = true, posts = 0;
      final wait = Completer<http.Response>();
      final store = BillingMemoryStore();
      final client = MockClient((_) {
        posts++;
        return wait.future;
      });
      addTearDown(client.close);
      final journal = commands(client, store, active: () => active);
      final first = journal.start(command(BillingAction.fund));
      await Future<void>.delayed(Duration.zero);
      active = false;
      wait.complete(response(compensation()));
      await expectLater(
        first,
        throwsA(
          isA<Failure>().having((e) => e.code, 'code', 'SESSION_CHANGED'),
        ),
      );
      await expectLater(journal.retry(), throwsA(isA<Failure>()));
      expect(posts, 1);
      final newOwner = commands(client, store, owner: 'creator');
      await newOwner.restore();
      expect(newOwner.pending, isNull);
      final newSession = commands(client, store, until: DateTime.utc(2098));
      await newSession.restore();
      expect(newSession.pending, isNull);
    },
  );
  test('a creator cannot start subscriptions or payments', () async {
    var posts = 0;
    final client = MockClient((_) async {
      posts++;
      return response({});
    });
    addTearDown(client.close);
    final journal = commands(client, BillingMemoryStore(), brand: false);
    for (final action in [
      BillingAction.subscribe,
      BillingAction.fund,
      BillingAction.confirm,
    ]) {
      await expectLater(
        journal.start(command(action)),
        throwsA(isA<Failure>()),
      );
    }
    expect(posts, 0);
  });
  test(
    'browser failure does not turn a successful subscription into another POST',
    () async {
      var posts = 0;
      final client = MockClient((_) async {
        posts++;
        return response(subscription());
      });
      addTearDown(client.close);
      final journal = commands(client, BillingMemoryStore());
      await journal.start(command(BillingAction.subscribe));
      await expectLater(
        journal.openBrowser(
          const PayPalReturn('subscription-return', 'subscription'),
          Uri.parse('https://www.sandbox.paypal.com/approve'),
          (_) async => throw const Failure('Browser unavailable'),
        ),
        throwsA(isA<Failure>()),
      );
      expect(journal.pending, isNull);
      expect(journal.browser, isNull);
      expect(posts, 1);
    },
  );
  test('matching browser return is persisted, reconciled once and never confirms funding', () async {
    final paths = <String>[];
    final client = MockClient((request) async {
      paths.add(request.url.path);
      return response(compensation());
    });
    addTearDown(client.close);
    final store = BillingMemoryStore();
    final journal = commands(client, store);
    const ticket = PayPalReturn('compensation-return', 'collaboration');
    await journal.openBrowser(
      ticket,
      Uri.parse('https://www.sandbox.paypal.com/checkout'),
      (_) async {},
    );
    final restored = commands(client, store);
    await restored.restore();
    expect(
      await restored.checkBrowserReturn(
        const PayPalReturn('compensation-return', 'different'),
      ),
      isNull,
    );
    expect(paths, isEmpty);
    final results = await Future.wait([
      restored.checkBrowserReturn(ticket),
      restored.checkBrowserReturn(),
    ]);
    expect(results.every((r) => r?.compensation != null), isTrue);
    expect(paths, hasLength(1));
    expect(paths.single, endsWith('/payment/refresh'));
    expect(restored.browser, isNull);
    expect(await restored.checkBrowserReturn(ticket), isNull);
  });
  test('billing mappings keep dates, provider details and financial audit identity', () async {
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/compensation/history')) {
        return response(
          page([
            {
              'id': 'audit',
              'operationId': 'operation',
              'actor': 'brand',
              'type': 'FUNDING_CAPTURED',
              'time': '2028-01-01T10:00:00Z',
            },
          ]),
        );
      }
      if (path.endsWith('/compensation')) {
        return response(compensation(funded: true, paid: true));
      }
      if (path.endsWith('/billing')) return response(page([method()]));
      return response(subscription(status: 'ACTIVE'));
    });
    addTearDown(client.close);
    final repo = remote(client);
    final paid = await repo.compensation('collaboration');
    expect(paid.fundedAt, DateTime.utc(2028, 1, 1, 10));
    expect(paid.paidAt, DateTime.utc(2028, 1, 2, 12));
    expect(paid.canPay, isFalse);
    final plan = await repo.currentSubscription();
    expect(plan.lastCheckedAt, DateTime.utc(2028));
    expect(plan.consentExpiresAt, DateTime.utc(2090));
    expect(plan.amount, '49.9');
    final history = (await repo.compensationHistory(
      'collaboration',
      0,
    )).items.single;
    expect(history.id, 'audit');
    expect(history.operationId, 'operation');
    expect(history.actor, 'brand');
    expect(
      (await repo.methods(0)).items.single.linkedAt,
      DateTime.utc(2028, 1, 1, 9),
    );
  });

  Future<http.Response> reads(
    http.Request request, {
    String plan = 'plan',
    String methodId = 'method',
    Map<String, Object?>? payment,
  }) async {
    final path = request.url.path;
    if (path.endsWith('/billing')) {
      return response(page([method(id: methodId)]));
    }
    if (path.endsWith('/subscription')) {
      return response(subscription(status: 'NONE'));
    }
    if (path.endsWith('/subscription-plans')) {
      return response([
        {
          'planId': plan,
          'name': 'Plan Pro',
          'description': 'Reportes',
          'amount': 49.9,
          'currency': 'USD',
          'benefits': [],
          'available': true,
        },
      ]);
    }
    if (path.endsWith('/compensation')) {
      return response(payment ?? compensation());
    }
    return response(page([], total: 0));
  }

  testWidgets('billing methods have working server pagination', (tester) async {
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    final indices = <int>[];
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/billing')) {
        final index = int.parse(request.url.queryParameters['page']!);
        indices.add(index);
        return response(
          page([method(id: 'page-$index')], index: index, total: 11),
        );
      }
      return reads(request);
    });
    addTearDown(client.close);
    await tester.binding.setSurfaceSize(const Size(500, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: BillingWorkspace(commands(client, BillingMemoryStore()), false),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('PayPal page-0'), findsOneWidget);
    await tester.tap(find.text('Más medios'));
    await tester.pumpAndSettle();
    expect(find.text('PayPal page-1'), findsOneWidget);
    expect(indices, [0, 1]);
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Más medios'),
          )
          .onPressed,
      isNull,
    );
  });
  testWidgets(
    'leaving and reopening billing recovers the old subscription and chosen method',
    (tester) async {
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      final payloads = <String>[];
      var failed = true;
      var currentPlan = 'plan';
      var currentMethod = 'method';
      final client = MockClient((request) async {
        if (request.method == 'POST') {
          payloads.add(request.body);
          if (failed) return response({'message': 'Connection lost'}, 500);
          return response(subscription());
        }
        return reads(request, plan: currentPlan, methodId: currentMethod);
      });
      addTearDown(client.close);
      final store = BillingMemoryStore();
      var journal = commands(client, store);
      await tester.binding.setSurfaceSize(const Size(500, 2000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => BillingWorkspace(journal, true),
                  ),
                ),
                child: const Text('Abrir pagos'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir pagos'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Elegir plan'));
      await tester.tap(find.text('Elegir plan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      expect(journal.pending, isNotNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      currentPlan = 'another-plan';
      currentMethod = 'another-method';
      failed = false;
      journal = commands(client, store);
      await tester.tap(find.text('Abrir pagos'));
      await tester.pumpAndSettle();
      expect(find.text('Operación sin confirmar'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Elegir plan'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Recuperar operación original'));
      await tester.pumpAndSettle();
      expect(payloads, hasLength(2));
      expect(payloads[0], payloads[1]);
      expect(journal.pending, isNull);
    },
  );
  testWidgets(
    'returning from PayPal refreshes compensation without initiating or confirming payment',
    (tester) async {
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      final posts = <String>[];
      final client = MockClient((request) async {
        if (request.method == 'POST') {
          posts.add(request.url.path);
          return response(compensation(funded: true, paid: true));
        }
        return reads(request);
      });
      addTearDown(client.close);
      await tester.binding.setSurfaceSize(const Size(500, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final journal = commands(client, BillingMemoryStore());
      await tester.pumpWidget(
        MaterialApp(home: CompensationScreen(journal, 'collaboration', true)),
      );
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(posts, hasLength(1));
      expect(posts.single, endsWith('/payment/refresh'));
      expect(find.textContaining('Ingreso confirmado'), findsOneWidget);
      expect(find.textContaining('Pagada '), findsOneWidget);
      expect(find.text('Confirmar ingreso'), findsNothing);
      expect(find.text('Iniciar pago'), findsNothing);
    },
  );
  testWidgets(
    'incidents block financial actions while history remains accessible',
    (tester) async {
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      final client = MockClient(
        (request) async => reads(request, payment: compensation(incidents: 1)),
      );
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: CompensationScreen(
            commands(client, BillingMemoryStore()),
            'collaboration',
            true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Iniciar pago'), findsNothing);
      expect(find.text('Confirmar ingreso'), findsNothing);
      expect(find.text('Historial financiero'), findsOneWidget);
      expect(find.text('1 incidencias abiertas'), findsOneWidget);
    },
  );

  testWidgets('linking updates automatically and stops after completion', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.binding.setSurfaceSize(const Size(500, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    var linked = false;
    var authorizationReads = 0;
    final posts = <String>[];
    final client = MockClient((request) async {
      if (request.method == 'POST') posts.add(request.url.path);
      if (request.url.path.endsWith('/authorizations/authorization')) {
        authorizationReads++;
        return response(
          authorization(status: linked ? 'LINKED' : 'PENDING_APPROVAL'),
        );
      }
      if (request.url.path.endsWith('/billing')) {
        return response(
          page(
            linked ? [method(purpose: 'PAYOUT')] : [],
            total: linked ? 1 : 0,
          ),
        );
      }
      return reads(request);
    });
    addTearDown(client.close);
    final journal = commands(client, BillingMemoryStore(), brand: false);
    await journal.restore();
    journal.authorizationId = 'authorization';
    await tester.pumpWidget(
      MaterialApp(home: BillingWorkspace(journal, false)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pendiente de aprobación'), findsOneWidget);
    linked = true;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Vinculada'), findsOneWidget);
    expect(find.text('PayPal method'), findsOneWidget);
    expect(find.text('Consultar autorización'), findsNothing);
    expect(find.text('Actualizar'), findsNothing);
    final completedReads = authorizationReads;
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(authorizationReads, completedReads);
    expect(posts, isEmpty);
  });

  testWidgets('subscription approval updates automatically using reads only', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.binding.setSurfaceSize(const Size(500, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    var active = false;
    var subscriptionReads = 0;
    final posts = <String>[];
    final client = MockClient((request) async {
      if (request.method == 'POST') posts.add(request.url.path);
      if (request.url.path.endsWith('/subscription')) {
        subscriptionReads++;
        return response(
          subscription(status: active ? 'ACTIVE' : 'APPROVAL_PENDING'),
        );
      }
      return reads(request);
    });
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: BillingWorkspace(commands(client, BillingMemoryStore()), true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Beneficios pendientes'), findsOneWidget);
    active = true;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Beneficios activos'), findsOneWidget);
    expect(find.text('Actualizar suscripción'), findsNothing);
    final completedReads = subscriptionReads;
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(subscriptionReads, completedReads);
    expect(posts, isEmpty);
  });

  testWidgets('payment polling pauses in background and stops once paid', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.binding.setSurfaceSize(const Size(500, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    var paid = false;
    var compensationReads = 0;
    final posts = <String>[];
    final client = MockClient((request) async {
      final payment = compensation(
        status: paid ? 'PAID' : 'PAYOUT_PENDING',
        funded: true,
        paid: paid,
      );
      if (request.method == 'POST') {
        posts.add(request.url.path);
        return response(payment);
      }
      if (request.url.path.endsWith('/compensation')) compensationReads++;
      return reads(request, payment: payment);
    });
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: CompensationScreen(
          commands(client, BillingMemoryStore()),
          'collaboration',
          true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(compensationReads, 2);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 10));
    expect(compensationReads, 2);
    expect(posts, isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(posts, [endsWith('/payment/refresh')]);

    paid = true;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pagada '), findsOneWidget);
    expect(find.text('Actualizar estado del envío'), findsNothing);
    final completedReads = compensationReads;
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(compensationReads, completedReads);
    expect(posts, hasLength(1));
  });
  testWidgets(
    'missing PayPal account explains next steps and survives automatic refresh',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.binding.setSurfaceSize(const Size(500, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      var posts = 0;
      final client = MockClient((request) async {
        if (request.method == 'POST') {
          posts++;
          return response({
            'message': 'Required payment method',
            'code': 'METHOD_REQUIRED',
          }, 422);
        }
        return reads(
          request,
          payment: compensation(status: 'AWAITING_COMPANY_APPROVAL'),
        );
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: CompensationScreen(
            commands(client, BillingMemoryStore()),
            'collaboration',
            true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Iniciar pago'));
      await tester.tap(find.text('Iniciar pago'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Falta una cuenta PayPal activa para continuar.'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Falta una cuenta PayPal activa para continuar.'),
        findsOneWidget,
      );
      expect(posts, 1);
    },
  );
}
