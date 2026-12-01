import 'package:material_ui/material_ui.dart';

import '../../../core/domain/failure.dart';
import '../../../core/presentation/ui.dart';
import '../domain/applicant.dart';
import '../domain/campaign.dart';
import 'campaign_screens.dart';

class ApplicantsScreen extends StatefulWidget {
  const ApplicantsScreen(
    this.repository,
    this.campaign,
    this.onSelected, {
    super.key,
  });
  final ApplicantRepository repository;
  final String campaign;
  final void Function(String application) onSelected;
  @override
  State<ApplicantsScreen> createState() => _ApplicantsScreenState();
}

class _ApplicantsScreenState extends State<ApplicantsScreen> {
  int page = 0;
  String? status;
  late Future<PagedResult<Applicant>> items = widget.repository.list(
    widget.campaign,
    page,
  );
  void reload() => setState(() {
    items = widget.repository.list(widget.campaign, page, status: status);
  });

  @override
  Widget build(BuildContext context) => Screen(
    'Postulantes',
    children: [
      DropdownButtonFormField<String>(
        initialValue: status,
        decoration: const InputDecoration(labelText: 'Estado'),
        items: const [
          DropdownMenuItem(child: Text('Todos')),
          DropdownMenuItem(value: 'PENDING', child: Text('Pendientes')),
          DropdownMenuItem(value: 'SELECTED', child: Text('Seleccionados')),
          DropdownMenuItem(value: 'REJECTED', child: Text('Rechazados')),
        ],
        onChanged: (value) {
          status = value;
          page = 0;
          reload();
        },
      ),
      AsyncContent(
        items,
        (result) => [
          if (result.items.isEmpty)
            const Notice('No hay postulaciones para estos filtros.'),
          for (final applicant in result.items)
            Panel(
              applicant.name,
              children: [
                Text(applicant.proposal.statusLabel),
                Text(applicant.niche),
              ],
              onTap: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ApplicantScreen(
                      widget.repository,
                      widget.campaign,
                      applicant.proposal.id,
                      widget.onSelected,
                    ),
                  ),
                );
                if (mounted) reload();
              },
            ),
          PageButtons(
            index: page,
            hasNext: result.hasNext,
            onPage: (value) {
              page = value;
              reload();
            },
          ),
        ],
        retry: reload,

        load: () =>
            widget.repository.list(widget.campaign, page, status: status),
      ),
    ],
  );
}

class ApplicantScreen extends StatefulWidget {
  const ApplicantScreen(
    this.repository,
    this.campaign,
    this.application,
    this.onSelected, {
    super.key,
  });
  final ApplicantRepository repository;
  final String campaign, application;
  final void Function(String) onSelected;
  @override
  State<ApplicantScreen> createState() => _ApplicantScreenState();
}

class _ApplicantScreenState extends State<ApplicantScreen>
    with FormStateActions<ApplicantScreen> {
  final reason = TextEditingController();
  late Future<Applicant> details = widget.repository.detail(
    widget.campaign,
    widget.application,
  );
  void reload() => setState(() {
    details = widget.repository.detail(widget.campaign, widget.application);
  });
  Future<void> decide(Applicant applicant, bool selected) => run(() async {
    final value = await widget.repository.decide(
      widget.campaign,
      applicant,
      selected,
      reason.text,
    );
    if (mounted) {
      setState(() {
        details = Future.value(value);
      });
    }
  });
  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Screen(
    'Detalle de postulante',
    children: [
      ...feedback,
      AsyncContent(
        details,
        (applicant) => [
          Panel(
            applicant.name,
            children: [
              Text(applicant.biography),
              Text(applicant.niche),
              Text(applicant.audience),
              Text(applicant.location),
              ...applicant.socialAccounts.map(Text.new),
            ],
          ),
          Panel(
            applicant.proposal.statusLabel,
            children: [
              Text(applicant.proposal.message),
              if (applicant.proposal.decisionReason != null)
                Text(applicant.proposal.decisionReason!),
            ],
          ),
          if (applicant.proposal.editable) ...[
            Entry('Motivo de la decisión', reason, lines: 3, enabled: !busy),
            ActionButton(
              'Seleccionar',
              busy ? null : () => decide(applicant, true),
            ),
            ActionButton(
              'Rechazar',
              busy ? null : () => decide(applicant, false),
              secondary: true,
            ),
          ],
          if (applicant.proposal.status == ApplicationStatus.selected)
            ActionButton(
              'Preparar acuerdo',
              busy ? null : () => widget.onSelected(applicant.proposal.id),
            ),
        ],
        retry: reload,

        load: () =>
            widget.repository.detail(widget.campaign, widget.application),
        autoRefresh: !busy,
      ),
    ],
  );
}
