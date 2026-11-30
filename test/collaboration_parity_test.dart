import 'dart:async';
import 'dart:convert';

import 'package:collabpro/core/domain/failure.dart';
import 'package:collabpro/core/domain/private_asset.dart';
import 'package:collabpro/core/infrastructure/api.dart';
import 'package:collabpro/core/infrastructure/remote_assets.dart';
import 'package:collabpro/core/presentation/asset_picker.dart';
import 'package:collabpro/core/presentation/operation_draft.dart';
import 'package:collabpro/core/presentation/workspace_ui.dart';
import 'package:collabpro/features/collaboration/application/workspace_actions.dart';
import 'package:collabpro/features/collaboration/domain/workspace.dart';
import 'package:collabpro/features/collaboration/infrastructure/remote_workspace.dart';
import 'package:collabpro/features/collaboration/presentation/workspace_screen.dart';
import 'package:collabpro/features/collaboration/presentation/resolution_editor.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final date = DateTime.utc(2027, 1, 1);
final delivery = DeliveryRecord(
  'piece',
  'collaboration',
  'obligation',
  9,
  'APPROVED',
  'submission-current',
  3,
  date,
  false,
  const DeliveryContent(
    ContentReference(url: 'https://example.test/current'),
    [],
    '',
  ),
  [],
  null,
  null,
);
const incident = IncidentRecord(
  'incident',
  'collaboration',
  'OTHER',
  'Problema',
  'OPEN',
  4,
  [],
  null,
);

http.Response jsonResponse(Object value) => http.Response(
  jsonEncode(value),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
RemoteCollaborations repository(http.Client client) => RemoteCollaborations(
  Api(Uri.parse('https://example.test/api/v1/'), client),
  'token',
);
Map<String, Object?> revision() => {
  'submission': {
    'id': 'old-submission',
    'revision': 1,
    'submittedAt': '2027-01-01T00:00:00Z',
    'late': true,
    'content': {
      'content': {'assetId': 'video'},
      'evidence': [
        {'url': 'https://example.test/evidence'},
        {'assetId': 'image'},
      ],
      'notes': 'Primera versión',
    },
  },
  'review': {
    'decision': 'REJECTED',
    'observations': 'Corregir audio',
    'correctionDeadline': '2027-01-02T00:00:00Z',
  },
  'correctionExtensions': [
    {
      'previousDeadline': '2027-01-02T00:00:00Z',
      'deadline': '2027-01-04T00:00:00Z',
      'acceptedAt': '2027-01-01T15:00:00Z',
    },
  ],
};
Map<String, Object?> incidentResponse() => {
  'id': 'incident',
  'collaborationId': 'collaboration',
  'category': 'OTHER',
  'description': 'Problema',
  'status': 'RESOLUTION_PROPOSED',
  'version': 5,
  'availableActions': [],
  'currentResolution': {
    'id': 'resolution',
    'status': 'PROPOSED',
    'terms': {
      'outcome': 'KEEP_AGREEMENT',
      'description': 'Solución',
      'evidence': [
        {'assetId': 'video'},
      ],
    },
  },
};

class TestAssets implements PrivateAssetRepository {
  @override
  Future<PrivateAsset> details(String prefix, String id) async =>
      PrivateAsset(id, 'video.mp4', 'video/mp4', 3);
  @override
  Future<PrivateDocument> download(String prefix, PrivateAsset asset) async =>
      PrivateDocument(
        asset.name,
        asset.mediaType,
        Uint8List.fromList([1, 2, 3]),
      );
  @override
  Future<PrivateAsset> upload(
    String path,
    PrivateDocument document,
    String requestId,
  ) => throw UnimplementedError();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('pending collaboration commands', () {
    test(
      'navigation retains original body, version callback and request ID',
      () async {
        final drafts = OperationDrafts(() => true);
        final first = drafts.obtain('collaboration/review/piece');
        final bodies = <Map<String, String>>[];
        final ids = <String>[];
        var calls = 0;
        Future<void> original(Map<String, String> body, String id) async {
          bodies.add(body);
          ids.add(id);
          calls++;
          if (calls == 1) throw const Failure('Sin respuesta', uncertain: true);
        }

        await expectLater(
          first.execute(original, {
            'expectedVersion': '9',
            'notes': 'Original',
          }),
          throwsA(isA<Failure>()),
        );
        first.fields['notes'] = 'Otro texto';
        final returned = drafts.obtain('collaboration/review/piece');
        expect(identical(first, returned), isTrue);
        var replacementCalled = false;
        await returned.execute((_, _) async {
          replacementCalled = true;
        }, {'expectedVersion': '10'});
        expect(replacementCalled, isFalse);
        expect(
          bodies,
          everyElement({'expectedVersion': '9', 'notes': 'Original'}),
        );
        expect(ids.toSet(), hasLength(1));
        expect(returned.completed, isTrue);
        expect(drafts.pending, isEmpty);
        expect(
          identical(first, drafts.obtain('collaboration/review/piece')),
          isFalse,
        );
      },
    );
    test(
      'deduplicates taps and rejects another command while pending',
      () async {
        final drafts = OperationDrafts(() => true);
        final draft = drafts.obtain('collaboration/one');
        final completer = Completer<void>();
        var calls = 0;
        final first = draft.execute((_, _) {
          calls++;
          return completer.future;
        }, {});
        final second = draft.execute((_, _) async {
          calls++;
        }, {});
        expect(identical(first, second), isTrue);
        await expectLater(
          drafts.obtain('collaboration/two').execute((_, _) async {}, {}),
          throwsA(isA<Failure>()),
        );
        completer.complete();
        await first;
        expect(calls, 1);
      },
    );
    test(
      'definitive conflict allows a refreshed version with a new ID',
      () async {
        final draft = OperationDraft(() => true);
        String? old;
        await expectLater(
          draft.execute((_, id) async {
            old = id;
            throw const Failure('Versión antigua', status: 409);
          }, {}),
          throwsA(isA<Failure>()),
        );
        expect(draft.locked, isFalse);
        await draft.execute((body, id) async {
          expect(id, isNot(old));
          expect(body['version'], '10');
        }, {'version': '10'});
        expect(draft.completed, isTrue);
      },
    );
    for (final status in [408, 429, 500, 503]) {
      test('HTTP $status keeps the original command', () async {
        final draft = OperationDraft(() => true);
        await expectLater(
          draft.execute(
            (_, _) async => throw Failure('Error', status: status),
            {},
          ),
          throwsA(isA<Failure>()),
        );
        expect(draft.requestId, isNotNull);
      });
    }

    for (final error in [
      const FormatException('Invalid response model'),
      StateError('Invalid response model'),
    ]) {
      test(
        'unconfirmed ${error.runtimeType} response retains request ID',
        () async {
          final draft = OperationDraft(() => true);
          await expectLater(
            draft.execute((_, _) async => throw error, {}),
            throwsA(same(error)),
          );
          expect(draft.requestId, isNotNull);
        },
      );
    }
    test('another session cannot recover previous commands', () async {
      var active = true;
      final draft = OperationDraft(() => active);
      var calls = 0;
      await expectLater(
        draft.execute((_, _) async {
          calls++;
          throw const Failure('Duda', uncertain: true);
        }, {}),
        throwsA(isA<Failure>()),
      );
      active = false;
      await expectLater(
        draft.retry(),
        throwsA(
          isA<Failure>().having((e) => e.code, 'code', 'SESSION_CHANGED'),
        ),
      );
      expect(calls, 1);
    });
    test(
      'invalid successful mutation response preserves the command ID',
      () async {
        final client = MockClient((_) async => http.Response('not-json', 200));
        addTearDown(client.close);
        final draft = OperationDraft(() => true);
        await expectLater(
          draft.execute((_, id) async {
            await Api(
              Uri.parse('https://example.test/'),
              client,
            ).request('command', method: 'POST', body: {'requestId': id});
          }, {}),
          throwsA(isA<Failure>().having((e) => e.uncertain, 'uncertain', true)),
        );
        expect(draft.requestId, isNotNull);
      },
    );
  });

  test(
    'all workspace filters reach the server with the selected page',
    () async {
      final requests = <http.Request>[];
      final client = MockClient((req) async {
        requests.add(req);
        return jsonResponse({'items': [], 'total': 0, 'page': 2, 'size': 10});
      });
      addTearDown(client.close);
      final repo = repository(client);
      await repo.agreements(2, status: 'PENDING');
      await repo.collaborations(2, status: 'ACTIVE');
      await repo.collaborations(2, status: 'COMPLETED', history: true);
      await repo.deliveries('c', 2, status: 'REJECTED');
      await repo.incidents('c', 2, status: 'OPEN');
      expect(requests.map((r) => r.url.queryParameters['status']), [
        'PENDING',
        'ACTIVE',
        'COMPLETED',
        'REJECTED',
        'OPEN',
      ]);
      expect(
        requests.map((r) => r.url.queryParameters['page']),
        everyElement('2'),
      );
      expect(requests[2].url.path, endsWith('/collaborations/history'));
      await repo.incidents('c', 0);
      expect(requests.last.url.queryParameters.containsKey('status'), isFalse);
    },
  );
  test('history preserves revision review, references, extensions and real pagination', () async {
    final client = MockClient(
      (_) async => jsonResponse({
        'items': [revision()],
        'total': 11,
        'page': 0,
        'size': 10,
      }),
    );
    addTearDown(client.close);
    final result = await repository(client).revisions(delivery, 0);
    expect(result.hasNext, isTrue);
    expect(result.items.single.status, 'REJECTED');
    expect(result.items.single.submissionId, 'old-submission');
    expect(result.items.single.content.content.assetId, 'video');
    expect(result.items.single.content.evidence.last.assetId, 'image');
    expect(
      result.items.single.extensions.single.deadline,
      DateTime.utc(2027, 1, 4),
    );
    expect(result.items.single.correctionDeadline, DateTime.utc(2027, 1, 4));
    expect(result.items.single.observations, 'Corregir audio');
  });
  test('resolution evidence is serialized and read in current and historical records', () async {
    final client = MockClient((req) async {
      if (req.method == 'POST') {
        final body = jsonDecode(req.body) as Json;
        expect(body['expectedVersion'], 4);
        expect(body['requestId'], 'same-key');
        expect((body['terms'] as Json)['evidence'], [
          {'url': 'https://example.test/proof'},
          {'assetId': 'video'},
        ]);
        return jsonResponse({'incident': incidentResponse()});
      }
      return jsonResponse({
        'items': [
          {
            'id': 'resolution',
            'status': 'PROPOSED',
            'terms': {
              'outcome': 'KEEP_AGREEMENT',
              'description': 'Solución',
              'evidence': [
                {'assetId': 'video'},
              ],
            },
          },
        ],
        'total': 1,
        'page': 0,
        'size': 10,
      });
    });
    addTearDown(client.close);
    final repo = repository(client);
    final result = await repo.proposeResolution(
      incident,
      'KEEP_AGREEMENT',
      'Solución',
      'same-key',
      evidence: const [
        ContentReference(url: 'https://example.test/proof'),
        ContentReference(assetId: 'video'),
      ],
    );
    expect(result.resolution!.evidence.single.assetId, 'video');
    expect(
      (await repo.resolutions(
        'incident',
        0,
      )).items.single.evidence.single.assetId,
      'video',
    );
  });
  test(
    'validates HTTPS references, duplicates and combined attachment limits',
    () {
      final client = MockClient((_) async => jsonResponse({}));
      addTearDown(client.close);
      final actions = WorkspaceActions(repository(client));
      for (final invalid in const [
        ContentReference(),
        ContentReference(assetId: ''),
        ContentReference(assetId: 'file', url: 'https://example.test'),
        ContentReference(url: 'http://example.test'),
        ContentReference(url: 'https://user:pass@example.test'),
      ]) {
        expect(
          () => actions.validateReference(invalid),
          throwsA(isA<Failure>()),
        );
      }
      expect(
        () => actions.validateEvidence(
          List.generate(11, (i) => ContentReference(assetId: '$i')),
        ),
        throwsA(isA<Failure>()),
      );
      expect(
        () => actions.validateEvidence(const [
          ContentReference(assetId: 'same'),
          ContentReference(assetId: 'same'),
        ]),
        throwsA(isA<Failure>()),
      );
      actions.validateEvidence(const [
        ContentReference(url: 'https://example.test/proof'),
        ContentReference(assetId: 'file'),
      ]);
      actions.validateEvidence([]);
    },
  );
  for (final type in ['image/webp', 'video/mp4']) {
    test(
      'uploads $type with authenticated multipart and stable idempotency key',
      () async {
        final client = MockClient((req) async {
          expect(req.headers['authorization'], 'Bearer token');
          expect(req.headers['idempotency-key'], 'upload-key');
          expect(
            req.headers['content-type'],
            startsWith('multipart/form-data'),
          );
          expect(utf8.decode(req.bodyBytes), contains('content-type: $type'));
          return jsonResponse({
            'asset': {
              'id': 'asset',
              'filename': 'file',
              'mediaType': type,
              'byteSize': 3,
            },
          });
        });
        addTearDown(client.close);
        final result =
            await RemoteAssets(
              Api(Uri.parse('https://example.test/'), client),
              'token',
            ).upload(
              'assets',
              PrivateDocument('file', type, Uint8List.fromList([1, 2, 3])),
              'upload-key',
            );
        expect(result.mediaType, type);
      },
    );
  }
  test('does not send empty, oversized or unsupported files', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return jsonResponse({});
    });
    addTearDown(client.close);
    final assets = RemoteAssets(
      Api(Uri.parse('https://example.test/'), client),
      'token',
    );
    for (final doc in [
      PrivateDocument('empty', 'video/mp4', Uint8List(0)),
      PrivateDocument('big', 'video/mp4', Uint8List(10 * 1024 * 1024 + 1)),
      PrivateDocument('bad', 'text/plain', Uint8List(2)),
    ]) {
      await expectLater(
        assets.upload('assets', doc, 'key'),
        throwsA(isA<Failure>()),
      );
    }
    expect(calls, 0);
  });
  test(
    'successful upload with an unreadable reply remains uncertain',
    () async {
      final client = MockClient((_) async => http.Response('invalid', 201));
      addTearDown(client.close);
      final assets = RemoteAssets(
        Api(Uri.parse('https://example.test/'), client),
        'token',
      );
      await expectLater(
        assets.upload(
          'assets',
          PrivateDocument('image.webp', 'image/webp', Uint8List(1)),
          'key',
        ),
        throwsA(isA<Failure>().having((e) => e.uncertain, 'uncertain', true)),
      );
    },
  );
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test(
      '$platform saves through native destination picker and reports cancellation',
      () async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        const channel = MethodChannel('collabpro/private_files');
        var accept = false;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              expect(call.method, 'save');
              expect(call.arguments['mediaType'], 'video/mp4');
              expect(call.arguments['name'], 'video.mp4');
              expect(call.arguments['bytes'], [1, 2, 3]);
              return accept;
            });
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null),
        );
        expect(
          await savePrivateAsset(TestAssets(), 'collaboration-assets', 'video'),
          isFalse,
        );
        accept = true;
        expect(
          await savePrivateAsset(TestAssets(), 'collaboration-assets', 'video'),
          isTrue,
        );
      },
    );
  }
  test(
    'opening evidence rejects untrusted URL schemes before launching',
    () async {
      for (final value in [
        'http://example.test',
        'file:///tmp/file',
        'javascript:alert(1)',
        'https://user:pass@example.test',
      ]) {
        await expectLater(openEvidenceLink(value), throwsA(isA<Failure>()));
      }
    },
  );

  test('correction can reuse previous content and evidence without duplicating the content as evidence', () async {
    Json? sent;
    final client = MockClient((request) async {
      sent = jsonDecode(request.body) as Json;
      return http.Response('{"message":"Conflict"}', 409);
    });
    addTearDown(client.close);
    final repo = repository(client);
    final old = DeliveryRecord(
      'piece',
      'collaboration',
      'obligation',
      9,
      'REJECTED',
      'old',
      1,
      date,
      false,
      const DeliveryContent(ContentReference(assetId: 'original-video'), [
        ContentReference(assetId: 'previous-image'),
      ], ''),
      [],
      null,
      null,
    );
    final workspace = CollaborationWorkspace(
      repo,
      brand: false,
      results: (_) => const SizedBox(),
      compensation: (_) => const SizedBox(),
      assets: TestAssets(),
      drafts: OperationDrafts(() => true),
    );
    final form = contentForm(workspace, 'collaboration', 'obligation', old);
    expect(form.initial['contentAsset'], 'original-video');
    await expectLater(
      form.submit({
        'contentAsset': 'original-video',
        'content': '',
        'evidence': 'https://example.test/proof',
        'previousEvidence': 'KEEP',
        'notes': 'Corrección',
        '_assets': 'new-image',
      }, 'key'),
      throwsA(isA<Failure>()),
    );
    expect(sent!['expectedVersion'], 9);
    expect((sent!['content'] as Json)['content'], {
      'assetId': 'original-video',
    });
    expect((sent!['content'] as Json)['evidence'], [
      {'assetId': 'previous-image'},
      {'url': 'https://example.test/proof'},
      {'assetId': 'new-image'},
    ]);
    await expectLater(
      form.submit({
        'contentAsset': 'new-video',
        'content': '',
        'evidence': 'https://example.test/proof',
        'previousEvidence': 'REMOVE',
        'notes': 'Corrección',
        '_assets': 'new-video',
      }, 'key-two'),
      throwsA(isA<Failure>()),
    );
    expect((sent!['content'] as Json)['content'], {'assetId': 'new-video'});
    expect((sent!['content'] as Json)['evidence'], [
      {'url': 'https://example.test/proof'},
    ]);
  });
  testWidgets(
    'resolution editor connects its evidence picker and sends links plus uploaded files',
    (tester) async {
      Json? sent;
      final client = MockClient((request) async {
        if (request.method == 'GET') {
          return jsonResponse({'items': [], 'page': 0, 'size': 10, 'total': 0});
        }
        sent = jsonDecode(request.body) as Json;
        return jsonResponse({'incident': incidentResponse()});
      });
      addTearDown(client.close);
      final drafts = OperationDrafts(() => true);
      final workspace = CollaborationWorkspace(
        repository(client),
        brand: false,
        results: (_) => const SizedBox(),
        compensation: (_) => const SizedBox(),
        assets: TestAssets(),
        drafts: drafts,
      );
      await tester.pumpWidget(
        MaterialApp(home: ResolutionEditor(workspace, incident)),
      );
      await tester.pumpAndSettle();
      final form = tester.widget<OperationForm>(find.byType(OperationForm));
      expect(form.assetPath, 'collaborations/collaboration/incident-assets');
      expect(form.drafts, same(drafts));
      expect(find.byType(AssetPicker), findsOneWidget);
      await form.submit({
        'outcome': 'KEEP_AGREEMENT',
        'description': 'Solución',
        'evidence': 'https://example.test/proof',
        'deadline': '',
        'delivery': '',
        '_assets': 'video',
      }, 'key');
      expect((sent!['terms'] as Json)['evidence'], [
        {'url': 'https://example.test/proof'},
        {'assetId': 'video'},
      ]);
    },
  );
  testWidgets(
    'changing a list filter resets pagination and clears back to all',
    (tester) async {
      final calls = <(int, String?)>[];
      await tester.pumpWidget(
        MaterialApp(
          home: RemoteList<String>(
            'Entregas',
            (page) async => const PagedResult([], 0, 0, 10),
            (_, value) => Text(value),
            statuses: const ['APPROVED', 'REJECTED'],
            loadFiltered: (page, status) async {
              calls.add((page, status));
              return PagedResult(['Registro'], 20, page, 10);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Siguiente'));
      await tester.pumpAndSettle();
      expect(calls.last, (1, null));
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rechazado').last);
      await tester.pumpAndSettle();
      expect(calls.last, (0, 'REJECTED'));
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Todos').last);
      await tester.pumpAndSettle();
      expect(calls.last, (0, null));
    },
  );
  testWidgets(
    'uncertain form restores inputs and original command after leaving',
    (tester) async {
      final drafts = OperationDrafts(() => true);
      var attempts = 0;
      final ids = <String>[];
      final seen = <String>[];
      var version = 9;
      Widget form() {
        final originalVersion = version;
        return OperationForm(
          'Revisar',
          const {'notes': 'Notas'},
          (fields, id) async {
            attempts++;
            ids.add(id);
            seen.add('$originalVersion:${fields['notes']}');
            if (attempts == 1) {
              throw const Failure('No confirmado', uncertain: true);
            }
          },
          drafts: drafts,
          operationKey: 'collaboration/review/piece',
        );
      }

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: (_) => form())),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Datos originales');
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      expect(drafts.pending, hasLength(1));
      await tester.pageBack();
      await tester.pumpAndSettle();
      version = 10;
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Datos originales'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      await tester.tap(find.text('Reintentar la misma operación'));
      await tester.pumpAndSettle();
      expect(seen, ['9:Datos originales', '9:Datos originales']);
      expect(ids.toSet(), hasLength(1));
      expect(drafts.pending, isEmpty);
      expect(find.text('Abrir'), findsOneWidget);
    },
  );
  testWidgets(
    'history enables next from total even when a response contains fewer than ten rows',
    (tester) async {
      final client = MockClient(
        (req) async => jsonResponse({
          'items': [revision()],
          'total': 11,
          'page': int.parse(req.url.queryParameters['page']!),
          'size': 10,
        }),
      );
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: DeliveryVersions(
            repository(client),
            delivery,
            assets: TestAssets(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Corregir audio'), findsOneWidget);
      expect(find.textContaining('Ampliación:'), findsOneWidget);
      expect(find.text('Abrir enlace'), findsOneWidget);
      expect(find.text('Guardar archivo adjunto'), findsNWidgets(2));
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Siguiente'),
            )
            .onPressed,
        isNotNull,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Siguiente'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Siguiente'),
            )
            .onPressed,
        isNull,
      );
    },
  );
}
