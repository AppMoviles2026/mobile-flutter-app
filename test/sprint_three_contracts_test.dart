import 'dart:convert';

import 'package:collabpro/core/application/private_store.dart';
import 'package:collabpro/core/domain/failure.dart';
import 'package:collabpro/core/infrastructure/api.dart';
import 'package:collabpro/core/presentation/workspace_ui.dart' show inputDate;
import 'package:collabpro/features/billing/application/paypal_links.dart';
import 'package:collabpro/features/campaign/application/campaign_workflows.dart';
import 'package:collabpro/features/campaign/domain/campaign.dart';
import 'package:collabpro/features/campaign/infrastructure/remote_campaigns.dart';
import 'package:collabpro/features/campaign/infrastructure/secure_drafts.dart';
import 'package:collabpro/features/identity/domain/business_profile.dart';
import 'package:collabpro/features/identity/infrastructure/remote_business_profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class MemoryStore implements PrivateStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

void main() {
  test('rejects normalized calendar dates before sending a command', () {
    expect(inputDate('2028-02-29 10:30').toLocal().day, 29);
    expect(() => inputDate('2026-02-30 10:30'), throwsA(isA<Failure>()));
    expect(() => inputDate('2026-11-28 25:00'), throwsA(isA<Failure>()));
  });
  const basics = CampaignBasics(
    'Título',
    'Objetivo',
    '',
    'Comida',
    'Audiencia',
    'Lima',
  );
  Map<String, dynamic> campaign(int version, {String title = 'Título'}) => {
    'id': 'campaign',
    'brandId': 'brand',
    'brandName': 'Marca',
    'title': title,
    'objective': 'Objetivo',
    'description': '',
    'category': 'Comida',
    'targetAudience': 'Audiencia',
    'location': 'Lima',
    'status': 'DRAFT',
    'version': version,
    'acceptsApplications': false,
    'requirements': [],
    'deliverables': [],
  };
  test('versioned campaign patch sends the version and preserves a conflicting draft', () async {
    final storage = MemoryStore();
    final drafts = SecureDrafts(storage, 'owner');
    var version = 2;
    final writes = <http.Request>[];
    final client = MockClient((request) async {
      if (request.method == 'GET') {
        return http.Response(
          jsonEncode(campaign(version)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      writes.add(request);
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(request.method, 'PATCH');
      expect(body['expectedVersion'], 2);
      expect(body['title'], 'Editado');
      return http.Response(
        jsonEncode(campaign(3, title: 'Editado')),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    addTearDown(client.close);
    final prepare = PrepareCampaign(
      RemoteCampaigns(
        Api(Uri.parse('https://example.test/api/v1/'), client),
        'token',
      ),
      drafts,
      'brand',
      () => 'key',
    );
    final edited = const CampaignBasics(
      'Editado',
      'Objetivo',
      '',
      'Comida',
      'Audiencia',
      'Lima',
    );
    await prepare(
      CampaignDraft(edited, id: 'campaign', serverVersion: 2),
      PreparationGoal.basics,
    );
    expect(writes, hasLength(1));
    expect((await drafts.load())!.serverVersion, 3);
    version = 4;
    await expectLater(
      prepare(
        CampaignDraft(edited, id: 'campaign', serverVersion: 3),
        PreparationGoal.basics,
      ),
      throwsA(
        isA<Failure>().having((failure) => failure.status, 'conflict', 409),
      ),
    );
    expect(writes, hasLength(1));
    expect((await drafts.load())!.basics.title, 'Editado');
    expect((await drafts.load())!.serverVersion, 3);
  });

  test('recovers a metadata write whose response was lost', () async {
    final drafts = SecureDrafts(MemoryStore(), 'owner');
    var serverVersion = 2;
    var serverTitle = 'Título';
    var patchCount = 0;
    final client = MockClient((request) async {
      if (request.method == 'PATCH') {
        patchCount++;
        serverVersion = 3;
        serverTitle = 'Editado';
        throw http.ClientException('connection lost');
      }
      return http.Response(
        jsonEncode(campaign(serverVersion, title: serverTitle)),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    addTearDown(client.close);
    final prepare = PrepareCampaign(
      RemoteCampaigns(
        Api(Uri.parse('https://example.test/api/v1/'), client),
        'token',
      ),
      drafts,
      'brand',
      () => 'key',
    );
    const edited = CampaignBasics(
      'Editado',
      'Objetivo',
      '',
      'Comida',
      'Audiencia',
      'Lima',
    );
    await expectLater(
      prepare(
        const CampaignDraft(edited, id: 'campaign', serverVersion: 2),
        PreparationGoal.basics,
      ),
      throwsA(isA<Failure>()),
    );
    final pending = (await drafts.load())!;
    expect(pending.pendingMetadata, isTrue);
    final recovered = await prepare(pending, PreparationGoal.basics);
    expect(recovered.version, 3);
    expect(patchCount, 1);
    expect((await drafts.load())!.serverVersion, 3);
    expect((await drafts.load())!.pendingMetadata, isFalse);
  });
  test('legacy drafts remain readable without a server version', () async {
    final storage = MemoryStore();
    storage.values['collabpro.draft.owner'] = jsonEncode({
      'id': 'campaign',
      'basics': {
        'title': basics.title,
        'objective': basics.objective,
        'category': basics.category,
        'description': '',
        'targetAudience': basics.audience,
        'location': basics.location,
      },
    });
    final restored = await SecureDrafts(storage, 'owner').load();
    expect(restored!.id, 'campaign');
    expect(restored.serverVersion, isNull);
    expect(restored.basics.title, basics.title);
  });

  test('business profile writes carry the fetched version', () async {
    final client = MockClient((request) async {
      expect(request.method, 'PUT');
      expect((jsonDecode(request.body) as Map)['expectedVersion'], 7);
      return http.Response(
        jsonEncode({
          'profileId': 'profile',
          'businessName': 'Marca',
          'description': 'Descripción',
          'category': 'Comida',
          'location': 'Lima',
          'version': 8,
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    addTearDown(client.close);
    final repo = RemoteBusinessProfile(
      Api(Uri.parse('https://example.test/api/v1/'), client),
      'token',
    );
    final saved = await repo.save(
      const BusinessProfile(
        'profile',
        'Marca',
        'Descripción',
        'Comida',
        'Lima',
        7,
      ),
    );
    expect(saved.version, 8);
  });

  test('PayPal callbacks only request state for a validated resource', () {
    const id = '12345678-1234-1234-1234-123456789abc';
    expect(
      paypalReturn(
        Uri.parse(
          'collabpro://billing-return?authorizationId=$id&status=LINKED',
        ),
      )!.id,
      id,
    );
    expect(
      paypalReturn(
        Uri.parse('collabpro://subscription-return?subscriptionId=$id'),
      )!.host,
      'subscription-return',
    );
    expect(
      paypalReturn(
        Uri.parse(
          'collabpro://billing-return?authorizationId=$id&authorizationId=$id',
        ),
      ),
      isNull,
    );
    expect(
      paypalReturn(Uri.parse('https://billing-return?authorizationId=$id')),
      isNull,
    );
    expect(
      paypalApproval(
        'https://www.sandbox.paypal.com/checkoutnow?token=example',
      )!.host,
      'www.sandbox.paypal.com',
    );
    expect(
      () => paypalApproval('https://sandbox.paypal.com.evil.test/'),
      throwsA(isA<Failure>()),
    );
  });
}
