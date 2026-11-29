import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/domain/failure.dart';
import '../../../core/presentation/ui.dart';
import '../application/campaign_workflows.dart';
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

  void reload() =>
      setState(() => items = widget.model.applications.applications(index));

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
            refresh: reload,
          ),
        ],
        retry: reload,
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
  late Future<Proposal> details = widget.model.applications.application(
    widget.id,
  );

  void reload() => setState(
    () => details = widget.model.applications.application(widget.id),
  );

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
      await widget.model.refreshActivity(
        () => widget.model.manage.cancel(proposal),
      );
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
          ActionButton(
            'Ver campaña',
            () => openPage(
              context,
              CampaignDetail(widget.model, proposal.campaignId, brand: false),
            ),
            secondary: true,
          ),
          ActionButton(
            'Verificar estado',
            busy ? null : reload,
            secondary: true,
          ),
        ],
        retry: reload,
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
    with FormStateActions<ProposalForm> {
  late final intent = widget.campaign == null
      ? ProposalIntent()
      : widget.model.proposals.putIfAbsent(
          widget.campaign!.id,
          ProposalIntent.new,
        );
  late final message = TextEditingController(
    text: widget.proposal?.message ?? intent.message,
  );
  late Proposal? proposal = widget.proposal;

  @override
  void dispose() {
    message.dispose();
    super.dispose();
  }

  Future<void> submit() => run(() async {
    final text = ManageApplications.validateMessage(message.text);
    final current = proposal;
    if (current != null) {
      await widget.model.refreshActivity(
        () => widget.model.manage.update(current, text),
      );
      if (mounted) Navigator.pop(context);
      return;
    }
    final campaign = widget.campaign!;
    intent.message = text;
    intent.key ??= const Uuid().v4();
    late Proposal sent;
    try {
      await widget.model.refreshActivity(() async {
        sent = await widget.model.manage.submit(
          campaign.id,
          text,
          intent.confirmed,
          intent.key!,
        );
      });
    } on Failure catch (failure) {
      if ([400, 403, 404, 422].contains(failure.status)) {
        if (mounted) setState(() => intent.key = null);
      }
      rethrow;
    }
    widget.model.proposals.remove(campaign.id);
    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => ProposalDetail(widget.model, sent.id),
        ),
      );
    }
  });

  Future<void> verify() => run(() async {
    if (proposal != null) {
      final latest = await widget.model.applications.application(proposal!.id);
      if (mounted) {
        setState(() {
          proposal = latest;
          message.text = latest.message;
        });
        notify(context, 'Se cargó la versión actual.');
      }
      return;
    }
    final id = widget.campaign!.id;
    for (var index = 0; ; index++) {
      final page = await widget.model.applications.applications(index);
      for (final item in page.items) {
        if (item.campaignId == id &&
            item.status != ApplicationStatus.cancelled) {
          widget.model.proposals.remove(id);
          if (mounted) {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => ProposalDetail(widget.model, item.id),
              ),
            );
          }
          return;
        }
      }
      if (!page.hasNext || !mounted) break;
    }
    if (mounted) {
      notify(
        context,
        'Todavía no hay una postulación activa para esta campaña.',
      );
    }
  });

  @override
  Widget build(BuildContext context) {
    final locked = intent.key != null;
    return Screen(
      proposal == null ? 'Preparar postulación' : 'Editar mensaje',
      subtitle: widget.campaign?.basics.title ?? proposal?.title,
      children: [
        ...feedback,
        Entry(
          'Mensaje para la empresa',
          message,
          lines: 5,
          enabled: !busy && !locked && (proposal?.editable ?? true),
        ),
        for (final requirement
            in widget.campaign?.requirements ?? const <Requirement>[])
          if (requirement.rule == RequirementRule.manualConfirmation &&
              requirement.id != null)
            CheckboxListTile(
              title: Text(requirement.description),
              subtitle: Text(
                requirement.mandatory ? 'Obligatorio' : 'Opcional',
              ),
              value: intent.confirmed.contains(requirement.id),
              onChanged: busy || locked
                  ? null
                  : (value) => setState(() {
                      if (value == true) {
                        intent.confirmed.add(requirement.id!);
                      } else {
                        intent.confirmed.remove(requirement.id);
                      }
                    }),
            )
          else
            ListTile(
              title: Text(requirement.description),
              subtitle: const Text('Validado por el servidor'),
            ),
        if (locked)
          const Notice('Verifica el estado o reintenta el mismo envío.'),
        ActionButton(
          proposal == null ? 'Enviar postulación' : 'Guardar mensaje',
          busy || !(proposal?.editable ?? true) ? null : submit,
        ),
        ActionButton('Verificar estado', busy ? null : verify, secondary: true),
      ],
    );
  }
}
