import 'dart:async';

import 'applicant_screens.dart';

import 'package:material_ui/material_ui.dart';

import '../../../core/domain/failure.dart';
import '../../../core/presentation/ui.dart';
import '../domain/campaign.dart';
import 'campaign_editor.dart';
import 'campaign_view_model.dart';
import 'proposal_screens.dart';

class CampaignList extends StatefulWidget {
  const CampaignList(this.model, this.brand, {super.key});
  final CampaignViewModel model;
  final bool brand;

  @override
  State<CampaignList> createState() => _CampaignListState();
}

class _CampaignListState extends State<CampaignList>
    with WidgetsBindingObserver {
  final query = TextEditingController();
  final category = TextEditingController();
  final location = TextEditingController();
  CompensationType? compensation;
  CampaignSearch filters = const CampaignSearch();
  late Future<PagedResult<Campaign>> items;
  int index = 0;
  bool get pendingFilters =>
      !widget.brand &&
      (query.text.trim() != filters.query ||
          category.text.trim() != filters.category ||
          location.text.trim() != filters.location ||
          compensation != filters.compensation);
  void edited() => setState(() {});
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true) {
      reload();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    for (final controller in [query, category, location]) {
      controller.addListener(edited);
    }
    items = widget.model.list(widget.brand, filters, index);
    widget.model.addListener(reload);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.model.removeListener(reload);
    for (final controller in [query, category, location]) {
      controller.dispose();
    }
    super.dispose();
  }

  void reload() =>
      setState(() => items = widget.model.list(widget.brand, filters, index));

  void search() {
    index = 0;
    filters = CampaignSearch(
      query: query.text.trim(),
      category: category.text.trim(),
      location: location.text.trim(),
      compensation: compensation,
    );
    reload();
  }

  Future<void> startCampaign() async {
    try {
      final saved = await widget.model.drafts.load();
      if (!mounted) return;
      if (saved?.creationKey != null) {
        notify(
          context,
          'Continúa el borrador local para verificar la creación pendiente.',
        );
        return;
      }
      if (saved != null) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('¿Comenzar otra campaña?'),
            content: const Text(
              'Se reemplazará la preparación local. Las campañas ya guardadas en el servidor se conservarán.',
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
        if (!mounted || confirmed != true) return;
      }
      openPage(context, CampaignEditor(widget.model));
    } on Object catch (failure) {
      if (mounted) notify(context, errorText(failure));
    }
  }

  void goToPage(int page) {
    if (pendingFilters) return;
    index = page;
    reload();
  }

  @override
  Widget build(BuildContext context) => Screen(
    widget.brand ? 'Mis campañas' : 'Explorar campañas',
    embedded: true,
    subtitle: widget.brand
        ? 'Prepara las condiciones y publica tus campañas.'
        : 'Encuentra oportunidades para tu contenido.',
    children: [
      if (widget.brand) ...[
        ActionButton('Nueva campaña', startCampaign),
        ActionButton(
          'Continuar borrador local',
          () => openPage(context, CampaignEditor(widget.model, resume: true)),
          secondary: true,
        ),
      ] else ...[
        Entry('Buscar por palabra clave', query),
        Entry('Categoría', category),
        Entry('Ubicación', location),
        DropdownButtonFormField<CompensationType>(
          key: ValueKey(compensation),
          initialValue: compensation,
          decoration: const InputDecoration(labelText: 'Tipo de compensación'),
          items: [
            const DropdownMenuItem(child: Text('Todas')),
            for (final type in CompensationType.values)
              DropdownMenuItem(
                value: type,
                child: Text(
                  Compensation(type, '').label.isEmpty
                      ? 'Dinero'
                      : Compensation(type, '').label,
                ),
              ),
          ],
          onChanged: (value) => setState(() => compensation = value),
        ),
        ActionButton('Buscar', search),
        ActionButton('Limpiar filtros', () {
          query.clear();
          category.clear();
          location.clear();
          compensation = null;
          search();
        }, secondary: true),
      ],
      if (pendingFilters)
        const Notice(
          'Los resultados corresponden a los filtros anteriores. Aplica la búsqueda o limpia los cambios para paginar.',
        ),
      AsyncContent(
        items,
        (page) => [
          Text('${page.total} campañas'),
          if (page.items.isEmpty) const Notice('No encontramos campañas.'),
          for (final item in page.items)
            CampaignCard(
              item,
              () => openPage(
                context,
                CampaignDetail(widget.model, item.id, brand: widget.brand),
              ),
            ),
          PageButtons(
            enabled: !pendingFilters,
            index: page.index,
            hasNext: page.hasNext,
            onPage: goToPage,
            refresh: reload,
          ),
        ],
        retry: reload,
      ),
    ],
  );
}

class PageButtons extends StatelessWidget {
  const PageButtons({
    super.key,
    required this.index,
    required this.hasNext,
    required this.onPage,
    required this.refresh,
    this.enabled = true,
  });
  final int index;
  final bool hasNext;
  final bool enabled;
  final ValueChanged<int> onPage;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      OutlinedButton(
        onPressed: !enabled || index == 0 ? null : () => onPage(index - 1),
        child: const Text('Anterior'),
      ),
      OutlinedButton(
        onPressed: enabled && hasNext ? () => onPage(index + 1) : null,
        child: const Text('Siguiente'),
      ),
      IconButton(
        tooltip: 'Actualizar',
        onPressed: refresh,
        icon: const Icon(Icons.refresh),
      ),
    ],
  );
}

class CampaignCard extends StatelessWidget {
  const CampaignCard(this.campaign, this.open, {super.key});
  final Campaign campaign;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) => Panel(
    campaign.basics.title,
    onTap: open,
    children: [
      Text(
        [
          campaign.brandName,
          campaign.basics.category,
          campaign.basics.location,
        ].where((value) => value.isNotEmpty).join(' • '),
      ),
      Text(
        '${campaign.status == CampaignStatus.open && !campaign.availableAt(DateTime.now()) ? 'No admite postulaciones' : campaign.statusLabel} • ${campaign.compensation?.label ?? 'Compensación por definir'}',
      ),
      if (campaign.deadline != null)
        Text('Postula hasta ${displayDate(campaign.deadline)}'),
    ],
  );
}

class CampaignDetail extends StatefulWidget {
  const CampaignDetail(
    this.model,
    this.id, {
    super.key,
    required this.brand,
    this.now = DateTime.now,
  });
  final CampaignViewModel model;
  final String id;
  final bool brand;
  final DateTime Function() now;

  @override
  State<CampaignDetail> createState() => _CampaignDetailState();
}

class _CampaignDetailState extends State<CampaignDetail>
    with FormStateActions<CampaignDetail>, WidgetsBindingObserver {
  Campaign? current;
  Timer? _deadline;
  int _revision = 0;
  late Future<Campaign> details = load();
  Future<Campaign> load() async {
    final revision = ++_revision;
    final value = await widget.model.campaigns.details(widget.id);
    if (mounted && revision == _revision) {
      current = value;
      _scheduleDeadline();
    }
    return value;
  }

  void _scheduleDeadline() {
    _deadline?.cancel();
    final value = current;
    if (value?.availableAt(widget.now()) != true || value!.deadline == null) {
      return;
    }
    _deadline = Timer(value.deadline!.difference(widget.now()), () {
      if (mounted) setState(() {});
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true) {
      reload();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _revision++;
    _deadline?.cancel();
    super.dispose();
  }

  void reload() => setState(() => details = load());

  Future<void> finish(bool discard) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          discard ? '¿Descartar el borrador?' : '¿Cerrar la campaña?',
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
    if (ok != true || !mounted) return;
    await run(() async {
      await widget.model.refreshActivity(() async {
        if (discard) {
          await widget.model.campaigns.discard(widget.id);
          if ((await widget.model.drafts.load())?.id == widget.id) {
            await widget.model.drafts.clear();
          }
        } else {
          await widget.model.campaigns.close(widget.id);
        }
      });
      if (mounted) Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) => Screen(
    'Detalle de campaña',
    children: [
      ...feedback,
      AsyncContent(
        details,
        (item) => [
          Panel(
            item.basics.title,
            tint: true,
            children: [
              Text('${item.brandName} • ${item.statusLabel}'),
              Text(item.basics.objective),
              if (item.basics.description.isNotEmpty)
                Text(item.basics.description),
              Text('Categoría · ${item.basics.category}'),
              if (item.basics.location.isNotEmpty)
                Text('Ubicación · ${item.basics.location}'),
              Text('Público objetivo · ${item.basics.audience}'),
              Text('Cierre de postulaciones · ${displayDate(item.deadline)}'),
            ],
          ),
          Panel(
            'Requisitos',
            children: [
              if (item.requirements.isEmpty)
                const Text('Sin requisitos adicionales.'),
              for (final requirement in item.requirements)
                Text(
                  '${requirement.description}${requirement.mandatory ? ' (obligatorio)' : ''}\n${requirement.rule.label}${requirement.expected == null ? '' : ': ${requirement.expected}'}',
                ),
            ],
          ),
          Panel(
            'Entregables',
            children: [
              if (item.deliverables.isEmpty)
                const Text('Sin entregables definidos.'),
              for (final delivery in item.deliverables)
                Text(
                  '${delivery.quantity} × ${delivery.type} · ${delivery.description}\nEntrega ${displayDate(delivery.deadline)}',
                ),
            ],
          ),
          Panel(
            'Compensación',
            children: [
              Text(item.compensation?.label ?? 'Por definir'),
              if (item.compensation != null)
                Text(item.compensation!.description),
            ],
          ),
          if (widget.brand && widget.model.applicants != null)
            ActionButton(
              'Ver postulantes',
              () => openPage(
                context,
                ApplicantsScreen(
                  widget.model.applicants!,
                  item.id,
                  (application) =>
                      widget.model.proposeAgreement?.call(application),
                ),
              ),
              secondary: true,
            ),
          if (widget.brand && item.status == CampaignStatus.draft) ...[
            ActionButton(
              'Editar condiciones',
              busy
                  ? null
                  : () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              CampaignEditor(widget.model, existing: item),
                        ),
                      );
                      if (mounted) reload();
                    },
            ),
            ActionButton(
              'Descartar borrador',
              busy ? null : () => finish(true),
              secondary: true,
            ),
          ],
          if (widget.brand && item.status == CampaignStatus.open)
            ActionButton(
              'Cerrar campaña',
              busy ? null : () => finish(false),
              secondary: true,
            ),
          if (!widget.brand) ...[
            if (item.availableAt(widget.now()))
              ActionButton(
                'Preparar o consultar mi postulación',
                () => openPage(
                  context,
                  ProposalForm(widget.model, campaign: item),
                ),
              )
            else ...[
              const Notice('Esta campaña no recibe postulaciones nuevas.'),
              ActionButton(
                'Consultar mi postulación',
                () => openPage(
                  context,
                  ProposalForm(widget.model, campaign: item),
                ),
                secondary: true,
              ),
            ],
            ActionButton(
              'Mis postulaciones',
              () => openPage(context, ProposalList(widget.model)),
              secondary: true,
            ),
          ],
          ActionButton('Actualizar detalle', reload, secondary: true),
        ],
        retry: reload,
      ),
    ],
  );
}
