import '../../../core/domain/failure.dart';
import '../domain/campaign.dart';
import 'campaign_workflows.dart';

enum ProposalWrite { submit, update, cancel }

class PendingProposalWrite {
  PendingProposalWrite(
    this.action,
    this.message,
    Set<String> confirmations,
    this.key,
    this.base,
  ) : confirmations = Set.unmodifiable(confirmations);
  final ProposalWrite action;
  final String message, key;
  final Set<String> confirmations;
  final Proposal? base;
}

/// One editor per campaign, retained for the lifetime of the current session.
class ApplicationWorkspace {
  ApplicationWorkspace(
    this.campaignId,
    this.campaigns,
    this.applications,
    this.newKey, {
    this.now = DateTime.now,
  });
  final String campaignId;
  final CampaignRepository campaigns;
  final ApplicationRepository applications;
  final String Function() newKey;
  final DateTime Function() now;
  Campaign? campaign;
  Proposal? base, latest;
  String message = '';
  Set<String> confirmed = {};
  PendingProposalWrite? pending;
  bool checked = false;
  bool busy = false;
  bool _initialized = false;

  bool get locked => busy || pending != null || latest != null;

  void bind(Proposal proposal) {
    _verifyResource(proposal);
    if (!_initialized) {
      base = proposal;
      message = proposal.message;
      confirmed = Set.of(proposal.confirmed);
      _initialized = true;
    }
  }

  void _verifyResource(Proposal proposal) {
    if (proposal.campaignId != campaignId ||
        (base != null && base!.id != proposal.id)) {
      throw const Failure('La respuesta no corresponde a esta postulación.');
    }
  }

  Future<Proposal?> findExisting() async {
    int? total;
    final seen = <String>{};
    Proposal? found;
    for (var index = 0; ; index++) {
      final page = await applications.applications(index, size: 100);
      total ??= page.total;
      if (page.index != index ||
          page.size < 1 ||
          page.total != total ||
          (page.items.isEmpty && seen.length < total)) {
        throw const Failure(
          'La lista cambió o está incompleta. Vuelve a verificar.',
        );
      }
      for (final item in page.items) {
        if (!seen.add(item.id)) {
          throw const Failure(
            'La consulta de postulaciones no es consistente.',
          );
        }
        if (item.campaignId == campaignId) {
          if (found != null) {
            throw const Failure(
              'Hay más de una postulación para esta campaña.',
            );
          }
          found = item;
        }
      }
      if (!page.hasNext) {
        if (seen.length != total) {
          throw const Failure(
            'No se pudo comprobar toda la lista de postulaciones.',
          );
        }
        return found == null ? null : applications.application(found.id);
      }
    }
  }

  Future<void> load() async {
    if (busy) return;
    busy = true;
    checked = false;
    try {
      final detail = await campaigns.details(campaignId);
      if (detail.id != campaignId) throw const Failure('Campaña diferente.');
      campaign = detail;
      await _verify();
      checked = true;
    } finally {
      busy = false;
    }
  }

  Future<void> verify() async {
    if (busy) return;
    busy = true;
    checked = false;
    try {
      await _verify();
      checked = true;
    } finally {
      busy = false;
    }
  }

  Future<void> _verify() async {
    final remote = base == null
        ? await findExisting()
        : await applications.application(base!.id);
    if (remote == null) return;
    _verifyResource(remote);
    final command = pending;
    if (command != null) {
      final matched = switch (command.action) {
        ProposalWrite.submit =>
          remote.message == command.message &&
              remote.confirmed.length == command.confirmations.length &&
              remote.confirmed.containsAll(command.confirmations),
        ProposalWrite.update =>
          remote.message == command.message &&
              remote.version > command.base!.version,
        ProposalWrite.cancel => remote.status == ApplicationStatus.cancelled,
      };
      if (matched) {
        _accept(remote);
      } else if (command.action == ProposalWrite.submit ||
          remote.version != command.base!.version ||
          remote.status != command.base!.status) {
        pending = null;
        latest = remote;
        base ??= remote;
      }
      return;
    }
    if (base == null) {
      // Preserve any local text and let the user explicitly choose the remote one.
      if (message.isNotEmpty) {
        base = remote;
        latest = remote;
      } else {
        _accept(remote);
      }
    } else if (base!.version != remote.version ||
        base!.status != remote.status ||
        base!.message != remote.message) {
      latest = remote;
    }
  }

  void _accept(Proposal remote) {
    _verifyResource(remote);
    base = remote;
    message = remote.message;
    confirmed = Set.of(remote.confirmed);
    latest = null;
    pending = null;
    _initialized = true;
  }

  void resolve({required bool keepLocal}) {
    if (busy || pending != null || latest == null) return;
    final local = message;
    _accept(latest!);
    if (keepLocal) message = local;
  }

  Future<Proposal?> save() async {
    if (busy) return null;
    if (latest != null) {
      throw const Failure('Resuelve el conflicto antes de guardar.');
    }
    if (pending == null) {
      if (!checked) {
        throw const Failure('Verifica la postulación antes de guardar.');
      }
      final text = ManageApplications.validateMessage(message);
      if (base != null && !base!.editable) {
        throw const Failure('Esta postulación ya no se puede editar.');
      }
      if (base == null) {
        if (campaign?.availableAt(now()) != true) {
          throw const Failure('Esta campaña no admite nuevas postulaciones.');
        }
        if (campaign!.requirements.any(
          (r) =>
              r.mandatory &&
              r.rule == RequirementRule.manualConfirmation &&
              !confirmed.contains(r.id),
        )) {
          throw const Failure('Confirma los requisitos obligatorios.');
        }
      }
      pending = PendingProposalWrite(
        base == null ? ProposalWrite.submit : ProposalWrite.update,
        text,
        confirmed,
        newKey(),
        base,
      );
    }
    return _execute();
  }

  Future<Proposal?> cancel(Proposal proposal) async {
    if (busy) return null;
    if (pending != null && pending!.action != ProposalWrite.cancel) {
      throw const Failure('Verifica primero la operación pendiente.');
    }
    bind(proposal);
    if (latest != null ||
        !base!.editable ||
        proposal.version != base!.version) {
      throw const Failure('La postulación cambió. Verifica su estado.');
    }
    pending ??= PendingProposalWrite(
      ProposalWrite.cancel,
      message,
      confirmed,
      newKey(),
      base,
    );
    return _execute();
  }

  Future<Proposal?> _execute() async {
    busy = true;
    final command = pending!;
    try {
      final remote = switch (command.action) {
        ProposalWrite.submit => await applications.submit(
          campaignId,
          command.message,
          command.confirmations,
          command.key,
        ),
        ProposalWrite.update => await applications.update(
          command.base!.id,
          command.message,
          command.base!.version,
        ),
        ProposalWrite.cancel => await applications.cancel(
          command.base!.id,
          command.base!.version,
        ),
      };
      _verifyResource(remote);
      // A repeated POST may return its original snapshot: read its current state.
      final Proposal current;
      try {
        current = await applications.application(remote.id);
      } on Failure catch (failure) {
        throw Failure(
          'La escritura fue recibida, pero no se pudo consultar su estado actual. Verifica antes de repetirla.',
          status: failure.status,
          code: failure.code,
          uncertain: true,
        );
      }
      if (current.id != remote.id) {
        throw const Failure(
          'No se pudo confirmar el resultado de la postulación.',
        );
      }
      _accept(current);
      return current;
    } on Failure catch (failure) {
      if (failure.status == 409) {
        await _verify();
        if (pending == null && latest == null && base != null) return base;
      } else if (!failure.uncertain &&
          failure.status != null &&
          failure.status! < 500 &&
          ![408, 429].contains(failure.status)) {
        pending = null;
      }
      rethrow;
    } finally {
      busy = false;
    }
  }
}
