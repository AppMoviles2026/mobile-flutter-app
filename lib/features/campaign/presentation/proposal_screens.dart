import 'package:material_ui/material_ui.dart';

import '../application/application_workspace.dart';

import '../../../core/presentation/ui.dart';
import '../../../core/presentation/automatic_refresh.dart';
import '../../../core/domain/failure.dart';
import '../domain/campaign.dart';
import 'campaign_screens.dart';
import 'campaign_view_model.dart';

class ProposalList extends StatefulWidget {
  const ProposalList(this.model, {super.key});
  final CampaignViewModel model;

  @override
  State<ProposalList> createState() => _ProposalListState();
}

class _ProposalListState extends State<ProposalList> {
  int index = 0;
  late Future<PagedResult<Proposal>> items = widget.model.applications
      .applications(index);

  void reload() => setState(() {
    items = widget.model.applications.applications(index);
  });

  @override
  Widget build(BuildContext context) => Screen(
    'Mis postulaciones',
    children: [
      AsyncContent(
        items,
        (page) => [
          Text('${page.total} postulaciones'),
          if (page.items.isEmpty) const Notice('Aún no tienes postulaciones.'),
          for (final item in page.items)
            Panel(
              item.title,
              children: [
                Text('${item.brand} • ${item.statusLabel}'),
                Text(displayDate(item.submittedAt)),
              ],
              onTap: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ProposalDetail(widget.model, item.id),
                  ),
                );
                if (mounted) reload();
              },
            ),
          PageButtons(
            index: index,
            hasNext: page.hasNext,
            onPage: (value) {
              index = value;
              reload();
            },
          ),
        ],
        retry: reload,

        load: () => widget.model.applications.applications(index),
      ),
    ],
  );
}

class ProposalDetail extends StatefulWidget {
  const ProposalDetail(this.model, this.id, {super.key});
  final CampaignViewModel model;
  final String id;

  @override
  State<ProposalDetail> createState() => _ProposalDetailState();
}

class _ProposalDetailState extends State<ProposalDetail>
    with FormStateActions<ProposalDetail> {
  late Future<Proposal> details = load();
  Future<Proposal> load() async {
    final remote = await widget.model.applications.application(widget.id);
    final editor = widget.model.proposal(remote.campaignId);
    editor.bind(remote);
    await editor.verify();
    return editor.latest ?? editor.base ?? remote;
  }

  void reload() => setState(() {
    details = load();
  });

  Future<void> cancel(Proposal proposal) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Cancelar postulación?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await run(() async {
      await widget.model.refreshActivity(() async {
        final editor = widget.model.proposal(proposal.campaignId);
        await editor.cancel(proposal);
      });
      if (mounted) reload();
    });
  }

  @override
  Widget build(BuildContext context) => Screen(
    'Detalle de postulación',
    children: [
      ...feedback,
      AsyncContent(
        details,
        (proposal) => [
          Panel(
            proposal.title,
            tint: true,
            children: [
              Text('${proposal.brand} • ${proposal.statusLabel}'),
              Text(displayDate(proposal.submittedAt)),
              Text(proposal.message),
              if (proposal.decidedAt != null)
                Text('Decisión · ${displayDate(proposal.decidedAt)}'),
              if (proposal.decisionReason?.isNotEmpty == true)
                Text(proposal.decisionReason!),
              Text('${proposal.confirmed.length} requisitos confirmados'),
            ],
          ),
          if (widget.model.proposal(proposal.campaignId).pending != null)
            const Notice(
              'Hay una operación sin confirmar. Abre el editor para verificar o reintentar.',
            ),
          if (proposal.editable) ...[
            ActionButton(
              'Editar mensaje',
              busy
                  ? null
                  : () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              ProposalForm(widget.model, proposal: proposal),
                        ),
                      );
                      if (mounted) reload();
                    },
            ),
            ActionButton(
              'Cancelar postulación',
              busy ? null : () => cancel(proposal),
              secondary: true,
            ),
          ],
          if (proposal.status == ApplicationStatus.selected &&
              widget.model.proposeAgreement != null)
            ActionButton(
              'Proponer o consultar acuerdo',
              busy
                  ? null
                  : () =>
                        run(() => widget.model.proposeAgreement!(proposal.id)),
            ),
          ActionButton(
            'Ver campaña',
            () => openPage(
              context,
              CampaignDetail(widget.model, proposal.campaignId, brand: false),
            ),
            secondary: true,
          ),
        ],
        retry: reload,

        load: load,
        autoRefresh: !busy,
      ),
    ],
  );
}

class ProposalForm extends StatefulWidget {
  const ProposalForm(this.model, {super.key, this.campaign, this.proposal});
  final CampaignViewModel model;
  final Campaign? campaign;
  final Proposal? proposal;

  @override
  State<ProposalForm> createState() => _ProposalFormState();
}

class _ProposalFormState extends State<ProposalForm>
    with FormStateActions<ProposalForm>, AutomaticRefresh<ProposalForm> {
  late final ApplicationWorkspace editor = widget.model.proposal(
    widget.campaign?.id ?? widget.proposal!.campaignId,
  );
  late final message = TextEditingController();
  bool loading = true;
  @override
  bool get automaticRefreshEnabled =>
      !busy && !loading && (editor.pending != null || error != null);
  @override
  Future<void> refreshAutomatically() => run(() async {
    final generation = refreshGeneration;
    await editor.load();
    if (automaticRefreshVisible && generation == refreshGeneration) {
      setState(() {
        error = null;
        if (message.text != editor.message) message.text = editor.message;
      });
    }
  });

  @override
  void automaticRefreshFailed(Object failure) =>
      setState(() => error = errorText(failure));

  @override
  void initState() {
    super.initState();
    if (widget.proposal != null) editor.bind(widget.proposal!);
    message.text = editor.message;
    message.addListener(() {
      if (!editor.locked) editor.message = message.text;
    });
    load();
  }

  Future<void> load() => run(() async {
    await editor.load();
    if (!mounted) return;
    setState(() {
      loading = false;
      message.text = editor.message;
    });
  });

  Future<void> submit() => run(() async {
    await widget.model.refreshActivity(() async {
      await editor.save();
    });
    if (mounted &&
        editor.base != null &&
        editor.pending == null &&
        editor.latest == null) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => ProposalDetail(widget.model, editor.base!.id),
        ),
      );
    }
  });

  Future<void> resolve(bool keep) async {
    final selected = editor.latest;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          keep ? '¿Conservar tu mensaje local?' : '¿Usar el mensaje guardado?',
        ),
        content: Text(
          keep
              ? 'Se conservará tu texto usando la versión consultada. Revísalo y pulsa Guardar; no se enviará automáticamente.'
              : 'El mensaje local será reemplazado por el del servidor.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (!mounted || ok != true || editor.latest != selected) return;
    setState(() {
      editor.resolve(keepLocal: keep);
      message.text = editor.message;
      error = null;
    });
  }

  @override
  void dispose() {
    message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locked = loading || busy || editor.locked;
    final proposal = editor.base;
    return Screen(
      proposal == null ? 'Preparar postulación' : 'Mi propuesta',
      subtitle: editor.campaign?.basics.title ?? widget.proposal?.title,
      children: [
        ...feedback,
        Entry(
          'Mensaje para la empresa',
          message,
          lines: 5,
          enabled: !locked && (proposal?.editable ?? true),
        ),
        if (proposal == null)
          for (final requirement
              in editor.campaign?.requirements ?? const <Requirement>[])
            if (requirement.rule == RequirementRule.manualConfirmation &&
                requirement.id != null)
              CheckboxListTile(
                title: Text(requirement.description),
                subtitle: Text(
                  requirement.mandatory ? 'Obligatorio' : 'Opcional',
                ),
                value: editor.confirmed.contains(requirement.id),
                onChanged: locked
                    ? null
                    : (value) => setState(() {
                        if (value == true) {
                          editor.confirmed.add(requirement.id!);
                        } else {
                          editor.confirmed.remove(requirement.id);
                        }
                      }),
              )
            else
              ListTile(
                title: Text(requirement.description),
                subtitle: Text(
                  'Verificado con tu perfil: ${requirement.expected ?? ""}',
                ),
              ),
        if (proposal != null)
          Panel(
            'Postulación registrada',
            children: [
              Text(proposal.statusLabel),
              Text(proposal.message),
              Text('Versión ${proposal.version}'),
              if (!proposal.editable)
                const Notice(
                  'Esta postulación no admite edición ni un nuevo envío.',
                ),
            ],
          ),
        if (editor.latest case final latest?)
          Panel(
            'La versión del servidor cambió',
            children: [
              Text(latest.statusLabel),
              Text(latest.message),
              Text('Versión ${latest.version}'),
              ActionButton(
                'Usar versión guardada',
                busy ? null : () => resolve(false),
                secondary: true,
              ),
              if (latest.editable)
                ActionButton(
                  'Conservar mi mensaje',
                  busy ? null : () => resolve(true),
                  secondary: true,
                ),
            ],
          ),
        if (editor.pending != null)
          const Notice(
            'Operación sin confirmar. Verifica o reintenta la misma operación; el texto permanece protegido.',
          ),
        if (editor.pending?.action == ProposalWrite.cancel)
          ActionButton(
            'Reintentar cancelación',
            busy
                ? null
                : () => run(() async {
                    await editor.cancel(editor.base!);
                    if (mounted) setState(() => message.text = editor.message);
                  }),
          )
        else
          ActionButton(
            editor.pending != null
                ? 'Reintentar la misma operación'
                : proposal == null
                ? 'Enviar postulación'
                : 'Guardar mensaje',
            loading ||
                    busy ||
                    editor.latest != null ||
                    !(proposal?.editable ?? true)
                ? null
                : submit,
          ),
      ],
    );
  }
}
