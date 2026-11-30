import 'dart:convert';

import '../../../core/application/private_store.dart';
import '../../../core/infrastructure/api.dart';
import '../application/campaign_workflows.dart';
import 'campaign_codec.dart';

class SecureDrafts implements DraftStore {
  SecureDrafts(this.store, String owner) : _key = 'collabpro.draft.$owner';
  final PrivateStore store;
  final String _key;
  Future<void> _work = Future.value();
  Future<T> _serial<T>(Future<T> Function() operation) {
    final next = _work.then((_) => operation());
    _work = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  @override
  Future<CampaignDraft?> load() => _serial(() async {
    final saved = await store.read(_key);
    if (saved == null) return null;
    final data = jsonDecode(saved) as Json;
    return CampaignDraft(
      CampaignCodec.basics(data['basics'] as Json),
      id: data['id'] as String?,
      serverVersion: data['serverVersion'] as int?,
      pendingMetadata: data['pendingMetadata'] == true,
      editor: (data['editor'] as Map?)?.cast<String, dynamic>(),
      creationKey: data['creationKey'] as String?,
      startedAt: DateTime.tryParse(data['startedAt'] as String? ?? ''),
      conditions: data['conditions'] == null
          ? null
          : CampaignCodec.conditions(data['conditions'] as Json),
    );
  });

  @override
  Future<void> save(CampaignDraft draft) => _serial(
    () => store.write(
      _key,
      jsonEncode({
        'basics': CampaignCodec.basicsBody(draft.basics),
        'editor': draft.editor,
        'id': draft.id,
        'serverVersion': draft.serverVersion,
        'pendingMetadata': draft.pendingMetadata,
        'creationKey': draft.creationKey,
        'startedAt': draft.startedAt?.toIso8601String(),
        'conditions': draft.conditions == null
            ? null
            : CampaignCodec.conditionsBody(draft.conditions!),
      }),
    ),
  );

  @override
  Future<void> clear() => _serial(() => store.delete(_key));
}
