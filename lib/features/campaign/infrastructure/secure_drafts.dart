import 'dart:convert';

import '../../../core/application/private_store.dart';
import '../../../core/infrastructure/api.dart';
import '../application/campaign_workflows.dart';
import 'campaign_codec.dart';

class SecureDrafts implements DraftStore {
  SecureDrafts(this.store, String owner) : _key = 'collabpro.draft.$owner';
  final PrivateStore store;
  final String _key;

  @override
  Future<CampaignDraft?> load() async {
    final saved = await store.read(_key);
    if (saved == null) return null;
    final data = jsonDecode(saved) as Json;
    return CampaignDraft(
      CampaignCodec.basics(data['basics'] as Json),
      id: data['id'] as String?,
      serverVersion: data['serverVersion'] as int?,
      pendingMetadata: data['pendingMetadata'] == true,
      creationKey: data['creationKey'] as String?,
      startedAt: DateTime.tryParse(data['startedAt'] as String? ?? ''),
      conditions: data['conditions'] == null
          ? null
          : CampaignCodec.conditions(data['conditions'] as Json),
    );
  }

  @override
  Future<void> save(CampaignDraft draft) => store.write(
    _key,
    jsonEncode({
      'basics': CampaignCodec.basicsBody(draft.basics),
      'id': draft.id,
      'serverVersion': draft.serverVersion,
      'pendingMetadata': draft.pendingMetadata,
      'creationKey': draft.creationKey,
      'startedAt': draft.startedAt?.toIso8601String(),
      'conditions': draft.conditions == null
          ? null
          : CampaignCodec.conditionsBody(draft.conditions!),
    }),
  );

  @override
  Future<void> clear() => store.delete(_key);
}
