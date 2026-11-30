import '../../../core/domain/failure.dart';
import '../domain/campaign.dart';

enum PreparationGoal { basics, conditions, publication }

class CampaignDraft {
  const CampaignDraft(
    this.basics, {
    this.conditions,
    this.id,
    this.creationKey,
    this.startedAt,
    this.serverVersion,
    this.pendingMetadata = false,
    this.editor,
  });
  final CampaignBasics basics;
  final CampaignConditions? conditions;
  final String? id, creationKey;
  final DateTime? startedAt;
  final int? serverVersion;
  final bool pendingMetadata;
  final Map<String, dynamic>? editor;
}

abstract interface class DraftStore {
  Future<CampaignDraft?> load();
  Future<void> save(CampaignDraft draft);
  Future<void> clear();
}

class PrepareCampaign {
  PrepareCampaign(
    this.repository,
    this.store,
    this.brandId,
    this.newKey, {
    this.now = DateTime.now,
  });
  final CampaignRepository repository;
  final DraftStore store;
  final String brandId;
  final String Function() newKey;
  final DateTime Function() now;

  bool _preparing = false;

  Future<Campaign> call(CampaignDraft draft, PreparationGoal goal) async {
    if (_preparing) throw const Failure('Ya hay una preparación en curso.');
    _preparing = true;
    try {
      return await _prepare(draft, goal);
    } finally {
      _preparing = false;
    }
  }

  Future<Campaign> _prepare(CampaignDraft draft, PreparationGoal goal) async {
    draft.basics.validate();
    final conditions = draft.conditions;
    if (goal != PreparationGoal.basics && conditions == null) {
      throw const Failure('Completa las condiciones de la campaña.');
    }
    if (draft.id == null && goal != PreparationGoal.basics) {
      conditions!.validate(now());
    }

    var id = draft.id;
    var version = draft.serverVersion;
    if (id == null) {
      final started = draft.startedAt ?? now();
      if (now().difference(started) >= const Duration(hours: 24)) {
        throw const Failure(
          'El reintento venció. Busca la campaña en Mis campañas.',
        );
      }
      final key = draft.creationKey ?? newKey();
      await store.save(
        CampaignDraft(
          draft.basics,
          conditions: conditions,
          editor: draft.editor,
          creationKey: key,
          startedAt: started,
        ),
      );
      final Campaign created;
      try {
        created = await repository.create(draft.basics, key);
      } on Failure catch (error) {
        if ([400, 403, 404, 422].contains(error.status)) {
          await store.save(
            CampaignDraft(
              draft.basics,
              conditions: conditions,
              editor: draft.editor,
            ),
          );
        }
        rethrow;
      }
      _verify(created, created.id);
      id = created.id;
      version = created.version;
    }
    await store.save(
      CampaignDraft(
        draft.basics,
        conditions: conditions,
        editor: draft.editor,
        id: id,
        serverVersion: version,
        pendingMetadata: draft.pendingMetadata,
      ),
    );
    var current = await repository.details(id);
    _verify(current, id);
    if (current.status == CampaignStatus.open &&
        goal == PreparationGoal.publication) {
      await store.clear();
      return current;
    }
    if (current.status != CampaignStatus.draft) {
      throw const Failure('La campaña ya no es un borrador.');
    }
    bool sameBasics(CampaignBasics a, CampaignBasics b) =>
        a.title == b.title &&
        a.objective == b.objective &&
        a.description == b.description &&
        a.category == b.category &&
        a.audience == b.audience &&
        a.location == b.location;
    if (draft.pendingMetadata &&
        sameBasics(current.basics, draft.basics) &&
        version != null &&
        current.version == version + 1) {
      version = current.version;
    }
    if (!sameBasics(current.basics, draft.basics)) {
      if (version == null || current.version != version) {
        throw const Failure(
          'Hay cambios recientes en el borrador. Recarga la campaña antes de reaplicar tus ediciones.',
          status: 409,
        );
      }
      await store.save(
        CampaignDraft(
          draft.basics,
          conditions: conditions,
          editor: draft.editor,
          id: id,
          serverVersion: version,
          pendingMetadata: true,
        ),
      );
      current = await repository.updateDraft(id, draft.basics, version);
      _verify(current, id);
      version = current.version;
    }
    await store.save(
      CampaignDraft(
        draft.basics,
        conditions: conditions,
        editor: draft.editor,
        id: id,
        serverVersion: version,
      ),
    );
    if (goal == PreparationGoal.basics) return current;
    conditions!.validate(now());
    if (!current.matchesConditions(conditions) &&
        (version == null || current.version != version)) {
      throw const Failure(
        'Hay cambios recientes en las condiciones. Recarga el borrador.',
        status: 409,
      );
    }
    if (!current.matchesConditions(conditions)) {
      current = await repository.saveConditions(
        id,
        conditions,
        expectedVersion: current.version,
      );
    }
    await store.save(
      CampaignDraft(
        draft.basics,
        conditions: conditions,
        editor: draft.editor,
        id: id,
        serverVersion: current.version,
      ),
    );
    _verify(current, id);
    if (goal == PreparationGoal.conditions) return current;
    try {
      current = await repository.publish(id);
    } on Failure catch (error) {
      if (error.status != 409) rethrow;
      current = await repository.details(id);
      if (current.status != CampaignStatus.open) rethrow;
    }
    _verify(current, id);
    if (current.status != CampaignStatus.open) {
      throw const Failure('No se pudo confirmar la publicación.');
    }
    await store.clear();
    return current;
  }

  void _verify(Campaign campaign, String id) {
    if (campaign.id != id || campaign.brandId != brandId) {
      throw const Failure('El servidor devolvió una campaña diferente.');
    }
  }
}

class ManageApplications {
  ManageApplications(this.campaigns, this.applications);
  final CampaignRepository campaigns;
  final ApplicationRepository applications;

  static String validateMessage(String message) {
    final text = message.trim();
    if (text.isEmpty || text.length > 4000) {
      throw const Failure('Escribe un mensaje de entre 1 y 4000 caracteres.');
    }
    return text;
  }

  Future<Proposal> submit(
    String id,
    String message,
    Set<String> confirmed,
    String key,
  ) async {
    final text = validateMessage(message);
    final latest = await campaigns.details(id);
    if (!latest.availableAt(DateTime.now())) {
      throw const Failure('La campaña ya no recibe postulaciones.');
    }
    final required = latest.requirements.where(
      (r) => r.mandatory && r.rule == RequirementRule.manualConfirmation,
    );
    if (required.any((r) => !confirmed.contains(r.id))) {
      throw const Failure('Confirma todos los requisitos obligatorios.');
    }
    return applications.submit(id, text, confirmed, key);
  }

  Future<Proposal> update(Proposal proposal, String message) => applications
      .update(proposal.id, validateMessage(message), proposal.version);

  Future<Proposal> cancel(Proposal proposal) =>
      applications.cancel(proposal.id, proposal.version);
}
