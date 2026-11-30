import 'dart:async';
import 'dart:convert';

import 'package:collabpro/core/domain/failure.dart';
import 'package:collabpro/core/infrastructure/api.dart';
import 'package:collabpro/core/presentation/workspace_ui.dart';
import 'package:collabpro/features/campaign/infrastructure/remote_applicants.dart';
import 'package:collabpro/features/collaboration/domain/workspace.dart'
    show ContentReference;
import 'package:collabpro/features/collaboration/infrastructure/remote_workspace.dart';
import 'package:collabpro/features/identity/infrastructure/remote_identity.dart';
import 'package:collabpro/features/performance/application/performance_inputs.dart';
import 'package:collabpro/features/performance/application/performance_workspace.dart';
import 'package:collabpro/features/performance/infrastructure/remote_reports.dart';
import 'package:collabpro/features/performance/presentation/performance_editors.dart';
import 'package:collabpro/features/performance/presentation/performance_links.dart';
import 'package:collabpro/features/performance/presentation/performance_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response response(Object data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
Map<String, Object?> page(List<Object> items, {int index = 0, int total = 1}) =>
    {'items': items, 'total': total, 'page': index, 'size': 10};
Map<String, Object?> collaboration({String status = 'ACTIVE'}) => {
  'id': 'c',
  'agreementId': 'agreement',
  'status': status,
  'requiredQuantity': 2,
  'approvedQuantity': 0,
  'openIncidentCount': 0,
  'canOpenIncident': true,
  'availableActions': [],
  'deliverables': [],
  'snapshot': {
    'termsVersion': 'terms',
    'title': 'Campaña',
    'brandName': 'Marca',
    'creatorName': 'Creador',
    'objective': 'Contenido',
    'proposal': 'Propuesta',
    'compensation': {},
    'acceptanceDeadline': '2025-01-01T00:00:00Z',
    'deliverables': [],
    'campaignId': 'campaign',
    'applicationId': 'application',
    'creatorId': 'creator',
  },
};
Map<String, Object?> delivery(
  String id, {
  String status = 'APPROVED',
  String? url = 'https://www.tiktok.com/@creator/video/12345',
  int piece = 1,
}) => {
  'id': 'piece-$id',
  'collaborationId': 'c',
  'obligationId': 'obligation',
  'pieceNumber': piece,
  'version': 2,
  'status': status,
  'availableActions': [],
  'currentSubmission': {
    'id': id,
    'revision': 2,
    'submittedAt': '2025-01-01T00:00:00Z',
    'late': false,
    'content': {
      'content': url == null ? {'assetId': 'file'} : {'url': url},
      'evidence': [],
      'notes': '',
    },
  },
};
Map<String, Object?> snapshot() => {
  'id': 'snapshot',
  'submissionId': 'submission',
  'sourceType': 'TIKTOK_API',
  'provider': 'TIKTOK',
  'periodKind': 'LIFETIME',
  'capturedAt': '2025-01-03T00:00:00Z',
  'period': {'start': '2025-01-01T00:00:00Z', 'end': '2025-01-02T00:00:00Z'},
  'metrics': {'VIEWS': 100},
};
Map<String, Object?> metrics({bool empty = true}) => {
  'collaborationId': 'c',
  'automaticAvailability': empty ? 'NO_DATA' : 'AVAILABLE',
  'availablePublications': empty ? 0 : 1,
  'manualEvidenceCount': 1,
  'publications': page(
    empty
        ? []
        : [
            {
              'publication': {
                'id': 'pub',
                'socialId': 'social',
                'postId': '12345',
                'platform': 'TIKTOK',
              },
              'availability': 'AVAILABLE',
              'appliesToCurrentContent': false,
              'bindings': [
                {
                  'submissionId': 'submission',
                  'publicationUrl':
                      'https://www.tiktok.com/@creator/video/12345',
                },
              ],
              'snapshot': snapshot(),
              'lastRefresh': {
                'status': 'SUCCESS',
                'checkedAt': '2025-01-03T00:00:00Z',
              },
            },
          ],
    total: empty ? 0 : 1,
  ),
};
Map<String, Object?> evidence(
  String id, {
  String status = 'UNVERIFIED',
  bool demo = false,
}) => {
  'id': id,
  'collaborationId': 'c',
  'submissionId': 'submission',
  'description': 'Evidencia $id',
  'references': [
    {'url': 'https://example.test/proof'},
  ],
  'claimedMetrics': {'VIEWS': 10},
  'observedAt': '2025-01-03T00:00:00Z',
  'period': {'start': '2025-01-01T00:00:00Z', 'end': '2025-01-02T00:00:00Z'},
  'submittedAt': '2025-01-03T01:00:00Z',
  'reviewedAt': status == 'VERIFIED' ? '2025-01-04T00:00:00Z' : null,
  'sourceType': 'MANUAL',
  'status': status,
  'version': 3,
  'demonstration': demo,
  'observations': null,
};
Map<String, Object?> mechanism({
  String availability = 'AVAILABLE',
  String status = 'ACTIVE',
  String kind = 'CODE',
  bool demo = false,
}) => {
  'id': 'mechanism',
  'collaborationId': 'c',
  'kind': kind,
  'label': 'Código campaña',
  'status': status,
  'availability': availability,
  'trackingUrl': kind == 'LINK'
      ? 'https://example.test/api/v1/public/attribution/${'a' * 43}'
      : null,
  'code': kind == 'CODE' ? 'CAMPANA' : null,
  'version': 4,
  'demonstration': demo,
  'createdAt': '2025-01-01T00:00:00Z',
};
Map<String, Object?> attribution({
  Map<String, Object?>? item,
  String start = '2025-01-01T00:00:00Z',
  String end = '2025-01-03T00:00:00Z',
}) => {
  'collaborationId': 'c',
  'availability': 'AVAILABLE',
  'period': {'start': start, 'end': end},
  'periodEndBoundary': 'EXCLUSIVE',
  'isEstimate': true,
  'totals': {'clicks': 1, 'inquiries': 2, 'codeRedemptions': 0},
  'demonstrationTotals': {'clicks': 0, 'inquiries': 5, 'codeRedemptions': 0},
  'warning': 'Son estimaciones, no ventas verificadas.',
  'sources': {'INQUIRY': 'BRAND_DECLARATION'},
  'mechanisms': page([
    {
      'mechanism': item ?? mechanism(),
      'interactions': {'clicks': 1, 'inquiries': 2, 'codeRedemptions': 0},
    },
  ]),
};
Map<String, Object?> applicant({
  bool active = true,
  String creator = 'creator',
}) => {
  'application': {
    'id': 'application',
    'campaignId': 'campaign',
    'campaignTitle': 'Campaña',
    'brandName': 'Marca',
    'message': 'Propuesta',
    'status': 'SELECTED',
    'submittedAt': '2025-01-01T00:00:00Z',
    'confirmedRequirementIds': [],
    'version': 1,
  },
  'creator': {
    'id': creator,
    'name': 'Creador',
    'active': active,
    'socialAccounts': [
      {'id': 'creator-tiktok', 'platform': 'TIKTOK', 'username': 'creator'},
    ],
  },
};
Future<http.Response> reads(
  http.Request request, {
  String state = 'ACTIVE',
  Map<String, Object?>? item,
}) async {
  final path = request.url.path;
  if (path.endsWith('/collaborations/c')) {
    return response(collaboration(status: state));
  }
  if (path.endsWith('/deliverables')) {
    return response(
      page([delivery('submission'), delivery('other', url: null)]),
    );
  }
  if (path.endsWith('/social-accounts/me')) {
    return response([
      {
        'id': 'social',
        'platform': 'TIKTOK',
        'status': 'ACTIVE',
        'username': 'creator',
      },
      {
        'id': 'instagram',
        'platform': 'INSTAGRAM',
        'status': 'ACTIVE',
        'username': 'creator',
      },
      {
        'id': 'revoked',
        'platform': 'TIKTOK',
        'status': 'REVOKED',
        'username': 'old',
      },
    ]);
  }
  if (path.endsWith('/applications/application')) return response(applicant());
  if (path.endsWith('/metrics')) return response(metrics());
  if (path.endsWith('/evidence')) return response(page([evidence('proof')]));
  if (path.contains('/performance-evidence/')) {
    return response(evidence(path.split('/').last));
  }
  if (path.endsWith('/attribution')) {
    return response(
      attribution(
        item: item,
        start: request.url.queryParameters['start'] ?? '2025-01-01T00:00:00Z',
        end: request.url.queryParameters['end'] ?? '2025-01-03T00:00:00Z',
      ),
    );
  }
  if (path.endsWith('/destinations')) return response([]);
  return response(page([], total: 0));
}

PerformanceWorkspace workspace(
  http.Client client, {
  bool brand = false,
  bool Function()? active,
}) {
  final api = Api(Uri.parse('https://example.test/api/v1/'), client);
  return PerformanceWorkspace(
    RemotePerformance(api, 'token'),
    RemoteCollaborations(api, 'token'),
    RemoteIdentity(api),
    RemoteApplicants(api, 'token'),
    'token',
    brand: brand,
    isActive: active ?? () => true,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('TikTok IDs come only from direct HTTPS video links', () {
    expect(
      PerformanceInputs.videoId(
        'https://www.tiktok.com/@creator/video/12345?lang=es',
      ),
      '12345',
    );
    for (final invalid in [
      'http://www.tiktok.com/@a/video/123',
      'https://tiktok.com.evil.test/@a/video/123',
      'https://www.tiktok.com:444/@a/video/123',
      'https://user:pass@tiktok.com/@a/video/123',
      'https://vm.tiktok.com/123',
      'https://www.tiktok.com/@a/video/abc',
    ]) {
      expect(PerformanceInputs.videoId(invalid), isNull);
    }
  });
  test('tracking links require the public route and token without query, fragment or credentials', () {
    final path = '/api/v1/public/attribution/${'a' * 43}';
    expect(
      PerformanceInputs.tracking('http://example.test:8081$path'),
      isNotNull,
    );
    for (final invalid in [
      'https://example.test$path?x=1',
      'https://example.test$path#x',
      'https://user:pass@example.test$path',
      'https://example.test/not-tracking',
      'javascript:alert(1)',
    ]) {
      expect(PerformanceInputs.tracking(invalid), isNull);
    }
  });
  test('manual evidence requires distinct references, valid periods and nonnegative metrics', () {
    PerformanceInputs.references(const [
      ContentReference(url: 'https://example.test'),
      ContentReference(assetId: 'file'),
    ]);
    for (final refs in [
      <ContentReference>[],
      const [ContentReference(url: 'http://example.test')],
      const [
        ContentReference(assetId: 'same'),
        ContentReference(assetId: 'same'),
      ],
      List.generate(11, (i) => ContentReference(assetId: '$i')),
    ]) {
      expect(() => PerformanceInputs.references(refs), throwsA(isA<Failure>()));
    }
    expect(
      () => PerformanceInputs.period(
        DateTime.utc(2025, 2),
        DateTime.utc(2025, 1),
      ),
      throwsA(isA<Failure>()),
    );
    expect(PerformanceInputs.metrics('views=0\nLIKES=42'), {
      'VIEWS': 0,
      'LIKES': 42,
    });
    for (final invalid in [
      'views=-1',
      'views=1.2',
      'other=1',
      'views=1\nVIEWS=2',
    ]) {
      expect(() => PerformanceInputs.metrics(invalid), throwsA(isA<Failure>()));
    }
  });
  test('creator sources include active TikTok and all nonrejected current submissions', () async {
    final indices = <int>[];
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/deliverables')) {
        final index = int.parse(request.url.queryParameters['page']!);
        indices.add(index);
        return response(
          index == 0
              ? page([
                  delivery('valid'),
                  delivery('rejected', status: 'REJECTED'),
                ], total: 11)
              : page(
                  [delivery('last-page', url: null, piece: 2)],
                  index: 1,
                  total: 11,
                ),
        );
      }
      return reads(request);
    });
    addTearDown(client.close);
    final data = await workspace(client).sources('c', automatic: true);
    expect(indices, [0, 1]);
    expect(data.socials.single.id, 'social');
    expect(data.submissions.map((s) => s.id), ['valid', 'last-page']);
    expect(data.submissions.last.label, contains('Pieza 2'));
    expect(data.submissions.last.postId, isNull);
  });
  test('brand sources use the creator from the selected application instead of brand socials', () async {
    final paths = <String>[];
    final client = MockClient((request) async {
      paths.add(request.url.path);
      return reads(request);
    });
    addTearDown(client.close);
    final data = await workspace(
      client,
      brand: true,
    ).sources('c', automatic: true);
    expect(data.socials.single.id, 'creator-tiktok');
    expect(paths.any((p) => p.endsWith('/social-accounts/me')), isFalse);
  });
  for (final wrong in [true, false]) {
    test(
      'unavailable or mismatched creators cannot supply metric accounts: $wrong',
      () async {
        final client = MockClient(
          (request) async =>
              request.url.path.endsWith('/applications/application')
              ? response(
                  applicant(
                    active: !wrong,
                    creator: wrong ? 'creator' : 'someone-else',
                  ),
                )
              : reads(request),
        );
        addTearDown(client.close);
        expect(
          (await workspace(
            client,
            brand: true,
          ).sources('c', automatic: true)).socials,
          isEmpty,
        );
      },
    );
  }
  test('metrics mapping preserves provenance, publication bindings and last refresh', () async {
    final client = MockClient((_) async => response(metrics(empty: false)));
    addTearDown(client.close);
    final report = await workspace(client).repository.metrics('c', 0);
    final pub = report.publications.items.single;
    expect(report.availablePublications, 1);
    expect(pub.lastRefresh!.status, 'SUCCESS');
    expect(pub.lastRefresh!.checkedAt, DateTime.utc(2025, 1, 3));
    expect(pub.bindings.single.url, contains('/video/12345'));
    expect(pub.appliesToCurrentContent, isFalse);
    expect(pub.snapshot!.submissionId, 'submission');
    expect(pub.snapshot!.periodKind, 'LIFETIME');
  });
  test(
    'evidence and interactions retain source, review and recorded dates',
    () async {
      final client = MockClient((request) async {
        if (request.url.path.contains('/performance-evidence/')) {
          return response(evidence('proof', status: 'VERIFIED'));
        }
        return response(
          page([
            {
              'id': 'event',
              'type': 'INQUIRY',
              'source': 'BRAND_DECLARATION',
              'occurredAt': '2025-01-02T00:00:00Z',
              'recordedAt': '2025-01-03T00:00:00Z',
              'evidenceId': 'proof',
              'evidenceStatus': 'UNVERIFIED',
              'includedInTotals': false,
              'demonstration': false,
            },
          ]),
        );
      });
      addTearDown(client.close);
      final repo = workspace(client).repository;
      final proof = await repo.evidenceDetail('proof');
      expect(proof.source, 'MANUAL');
      expect(proof.reviewedAt, DateTime.utc(2025, 1, 4));
      final event = (await repo.interactions('mechanism', 0)).items.single;
      expect(event.recordedAt, DateTime.utc(2025, 1, 3));
      expect(event.evidenceId, 'proof');
      expect(event.included, isFalse);
    },
  );
  test('supporting evidence includes unverified matching-demo records and excludes rejected and mixed data', () async {
    final client = MockClient(
      (request) async => response(
        page([
          evidence('unverified'),
          evidence('verified', status: 'VERIFIED'),
          evidence('rejected', status: 'REJECTED'),
          evidence('demo', demo: true),
        ]),
      ),
    );
    addTearDown(client.close);
    final data = await workspace(
      client,
      brand: true,
    ).supportingEvidence('c', RemotePerformance.mechanism(mechanism()));
    expect(data.map((e) => e.id), ['unverified', 'verified']);
  });
  test(
    'cancelled collaborations and wrong roles cannot issue performance writes',
    () async {
      var posts = 0;
      final client = MockClient((request) async {
        if (request.method == 'POST') posts++;
        return reads(request, state: 'CANCELLED');
      });
      addTearDown(client.close);
      final flow = workspace(client);
      await expectLater(
        flow.write('c', 'request', () async {
          posts++;
        }),
        throwsA(isA<Failure>()),
      );
      await expectLater(
        flow.write('c', 'request', () async {
          posts++;
        }, asBrand: true),
        throwsA(isA<Failure>()),
      );
      expect(posts, 0);
    },
  );
  test('uncertain refresh retains its original source IDs and key after cancellation', () async {
    var cancelled = false, failed = true;
    final payloads = <String>[];
    final client = MockClient((request) async {
      if (request.method == 'POST') {
        payloads.add(request.body);
        if (failed) return response({'message': 'Lost response'}, 503);
        return response({
          'refresh': {'status': 'SUCCESS', 'checkedAt': '2025-01-03T00:00:00Z'},
        });
      }
      return reads(request, state: cancelled ? 'CANCELLED' : 'ACTIVE');
    });
    addTearDown(client.close);
    final flow = workspace(client);
    final draft = flow.drafts.obtain('c/metrics');
    await expectLater(
      draft.execute(
        (_, id) => flow.write('c', id, () async {
          await flow.repository.refresh(
            'c',
            'social',
            'submission',
            '12345',
            id,
          );
        }),
        {},
      ),
      throwsA(isA<Failure>()),
    );
    failed = false;
    cancelled = true;
    await draft.retry();
    expect(payloads, hasLength(2));
    expect(payloads[0], payloads[1]);
    expect(draft.completed, isTrue);
  });
  test(
    'late metric replies cannot complete a command from another session',
    () async {
      var active = true;
      final wait = Completer<http.Response>();
      final client = MockClient(
        (request) => request.method == 'POST' ? wait.future : reads(request),
      );
      addTearDown(client.close);
      final flow = workspace(client, active: () => active);
      final work = flow.write('c', 'key', () async {
        await flow.repository.refresh(
          'c',
          'social',
          'submission',
          '12345',
          'key',
        );
      });
      await Future<void>.delayed(Duration.zero);
      active = false;
      wait.complete(
        response({
          'refresh': {'status': 'SUCCESS', 'checkedAt': '2025-01-03T00:00:00Z'},
        }),
      );
      await expectLater(
        work,
        throwsA(
          isA<Failure>().having((e) => e.code, 'code', 'SESSION_CHANGED'),
        ),
      );
    },
  );
  test(
    'interaction requests carry the same start and exclusive end on every page',
    () async {
      final queries = <Map<String, String>>[];
      final client = MockClient((request) async {
        queries.add(request.url.queryParameters);
        return response(page([], total: 0));
      });
      addTearDown(client.close);
      final repo = workspace(client).repository;
      for (final index in [0, 1]) {
        await repo.interactions(
          'mechanism',
          index,
          start: DateTime.utc(2025),
          end: DateTime.utc(2025, 1, 3),
        );
      }
      expect(
        queries.map((q) => q['start']),
        everyElement('2025-01-01T00:00:00.000Z'),
      );
      expect(
        queries.map((q) => q['end']),
        everyElement('2025-01-03T00:00:00.000Z'),
      );
    },
  );
  test('attribution keeps estimated sources and rejects incompatible period semantics', () async {
    var valid = true;
    final client = MockClient((_) async {
      final data = attribution();
      if (!valid) data['periodEndBoundary'] = 'INCLUSIVE';
      return response(data);
    });
    addTearDown(client.close);
    final repo = workspace(client).repository;
    final report = await repo.attribution('c', 0);
    expect(report.sources, {'INQUIRY': 'BRAND_DECLARATION'});
    expect(report.demoTotals['inquiries'], 5);
    valid = false;
    await expectLater(repo.attribution('c', 0), throwsA(isA<Failure>()));
  });
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test(
      'native share sheet receives the mechanism text on $platform',
      () async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        const channel = MethodChannel('collabpro/sharing');
        final sent = <String>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              expect(call.method, 'share');
              sent.add(call.arguments['text'] as String);
              return null;
            });
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null),
        );
        await sharePerformance('CAMPANA');
        expect(sent, ['CAMPANA']);
      },
    );
  }

  Future<void> large(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  testWidgets(
    'a report with no publications can initiate its first automatic query',
    (tester) async {
      var refreshed = false;
      Json? body;
      final client = MockClient((request) async {
        if (request.method == 'POST') {
          body = jsonDecode(request.body) as Json;
          refreshed = true;
          return response({
            'refresh': {
              'status': 'SUCCESS',
              'checkedAt': '2025-01-03T00:00:00Z',
            },
          });
        }
        if (request.url.path.endsWith('/metrics')) {
          return response(metrics(empty: !refreshed));
        }
        return reads(request);
      });
      addTearDown(client.close);
      await large(tester);
      await tester.pumpWidget(
        MaterialApp(home: PerformanceScreen(workspace(client), 'c')),
      );
      await tester.pumpAndSettle();
      expect(find.text('0 publicaciones con datos'), findsOneWidget);
      await tester.tap(find.text('Consultar métricas de TikTok'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Preparar consulta'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(DropdownButtonFormField<String>), findsNWidgets(2));
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      expect(body!['socialId'], 'social');
      expect(body!['submissionId'], 'submission');
      expect(body!['postId'], '12345');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('1 publicaciones con datos'), findsOneWidget);
      expect(find.textContaining('Última consulta'), findsOneWidget);
    },
  );
  testWidgets(
    'manual evidence uses a submission selector, supports multiline links and validates future observations',
    (tester) async {
      Json? sent;
      final client = MockClient((request) async {
        if (request.method == 'POST') {
          sent = jsonDecode(request.body) as Json;
          return response({'evidence': evidence('new')});
        }
        return reads(request);
      });
      addTearDown(client.close);
      await large(tester);
      await tester.pumpWidget(
        MaterialApp(home: EvidenceEditor(workspace(client), 'c')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Completar evidencia'));
      await tester.pumpAndSettle();
      final form = tester.widget<OperationForm>(find.byType(OperationForm));
      expect(
        form.choices['submission']!.keys,
        containsAll(['', 'submission', 'other']),
      );
      final fields = {
        'submission': 'other',
        'description': 'Mis resultados',
        'evidence': 'https://example.test/one\nhttps://example.test/two',
        'metrics': 'views=10',
        'observed': '2025-01-03 00:00',
        'start': '2025-01-01 00:00',
        'end': '2025-01-02 00:00',
        '_assets': '',
      };
      await form.submit(fields, 'key');
      expect(sent!['submissionId'], 'other');
      expect((sent!['references'] as List), hasLength(2));
      await expectLater(
        form.submit({...fields, 'observed': '2099-01-01 00:00'}, 'other-key'),
        throwsA(isA<Failure>()),
      );
    },
  );
  testWidgets(
    'evidence list exposes state filters and resets the server page',
    (tester) async {
      final queries = <Map<String, String>>[];
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/evidence')) {
          queries.add(request.url.queryParameters);
        }
        return reads(request);
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(home: EvidenceList(workspace(client, brand: true), 'c')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verificada').last);
      await tester.pumpAndSettle();
      expect(queries.last['status'], 'VERIFIED');
      expect(queries.last['page'], '0');
    },
  );
  testWidgets(
    'applied attribution period reaches the interaction history unchanged',
    (tester) async {
      final queries = <Map<String, String>>[];
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/interactions')) {
          queries.add(request.url.queryParameters);
        }
        return reads(request);
      });
      addTearDown(client.close);
      await large(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: AttributionScreen(workspace(client, brand: true), 'c'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), '2025-01-01 00:00Z');
      await tester.enterText(find.byType(TextField).at(1), '2025-01-02 00:00Z');
      await tester.tap(find.text('Aplicar periodo'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Ver interacciones'));
      await tester.tap(find.text('Ver interacciones'));
      await tester.pumpAndSettle();
      expect(queries.single['start'], '2025-01-01T00:00:00.000Z');
      expect(queries.single['end'], '2025-01-02T00:00:00.000Z');
    },
  );
  testWidgets(
    'partial attribution dates do not replace the last applied period',
    (tester) async {
      var reports = 0;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/attribution')) reports++;
        return reads(request);
      });
      addTearDown(client.close);
      await large(tester);
      await tester.pumpWidget(
        MaterialApp(home: AttributionScreen(workspace(client), 'c')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '2025-01-01 00:00');
      await tester.tap(find.text('Aplicar periodo'));
      await tester.pumpAndSettle();
      expect(reports, 1);
      expect(
        find.text('Completa ambas fechas o deja ambas vacías.'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'cancelled collaboration removes metric creation and evidence review actions',
    (tester) async {
      final client = MockClient(
        (request) async => reads(request, state: 'CANCELLED'),
      );
      addTearDown(client.close);
      final flow = workspace(client, brand: true);
      await tester.pumpWidget(MaterialApp(home: PerformanceScreen(flow, 'c')));
      await tester.pumpAndSettle();
      expect(find.text('Consultar métricas de TikTok'), findsNothing);
      await tester.pumpWidget(
        MaterialApp(home: EvidenceScreen(flow, 'c', 'proof')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Verificar evidencia'), findsNothing);
      expect(find.text('Rechazar evidencia'), findsNothing);
    },
  );
  testWidgets(
    'unavailable mechanisms retain read access but disable sharing and recording',
    (tester) async {
      final client = MockClient(
        (request) async => reads(
          request,
          item: mechanism(availability: 'INACTIVE', status: 'INACTIVE'),
        ),
      );
      addTearDown(client.close);
      await large(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: AttributionScreen(workspace(client, brand: true), 'c'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Compartir'), findsNothing);
      expect(find.text('Copiar'), findsNothing);
      expect(find.text('Abrir enlace público'), findsNothing);
      expect(find.text('Registrar interacción'), findsNothing);
      expect(find.text('Ver interacciones'), findsOneWidget);
      expect(find.text('Activar'), findsOneWidget);
    },
  );
  testWidgets(
    'link interactions restrict types and preserve their event ID on retry',
    (tester) async {
      final payloads = <String>[];
      var failed = true;
      final client = MockClient((request) async {
        if (request.method == 'POST') {
          payloads.add(request.body);
          return failed
              ? response({'message': 'lost'}, 503)
              : response({'interaction': {}});
        }
        return reads(request);
      });
      addTearDown(client.close);
      await large(tester);
      final flow = workspace(client, brand: true);
      final link = RemotePerformance.mechanism(mechanism(kind: 'LINK'));
      await tester.pumpWidget(
        MaterialApp(home: InteractionForm(flow, 'c', link)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Completar declaración'));
      await tester.pumpAndSettle();
      final form = tester.widget<OperationForm>(find.byType(OperationForm));
      expect(form.choices['type']!.keys, ['INQUIRY']);
      final fields = {
        'type': 'INQUIRY',
        'time': '2025-01-02 00:00Z',
        'evidence': 'proof',
      };
      final draft = flow.drafts.obtain('c/interaction/mechanism');
      await expectLater(
        draft.execute(form.submit, fields),
        throwsA(isA<Failure>()),
      );
      failed = false;
      await draft.retry();
      expect(payloads, hasLength(2));
      expect(payloads[0], payloads[1]);
      final body = jsonDecode(payloads.first) as Json;
      expect(body['eventId'], body['requestId']);
    },
  );
}
