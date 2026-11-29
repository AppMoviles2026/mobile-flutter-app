import 'package:material_ui/material_ui.dart';

import '../../../core/domain/failure.dart';
import '../../../core/presentation/ui.dart';
import '../application/campaign_workflows.dart';
import '../domain/campaign.dart';
import 'campaign_view_model.dart';

class CampaignEditor extends StatefulWidget {
  const CampaignEditor(
    this.model, {
    super.key,
    this.resume = false,
    this.existing,
  });
  final CampaignViewModel model;
  final bool resume;
  final Campaign? existing;

  @override
  State<CampaignEditor> createState() => _CampaignEditorState();
}

class _CampaignEditorState extends State<CampaignEditor>
    with FormStateActions<CampaignEditor> {
  final fields = <String, TextEditingController>{};
  final requirements = <_RequirementFields>[];
  final deliveries = <_DeliveryFields>[];
  CampaignDraft? draft;
  bool loading = true;
  bool terms = false;
  CompensationType compensation = CompensationType.cash;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    await run(() async {
      final existing = widget.existing;
      final saved = await widget.model.drafts.load();
      if (!mounted) return;
      if (widget.resume && saved == null) {
        throw const Failure('No tienes un borrador local para continuar.');
      }
      if (saved?.creationKey != null && !widget.resume) {
        throw const Failure(
          'Hay una creación pendiente. Continúa el borrador local para verificarla.',
        );
      }
      final selected =
          widget.resume || (existing != null && existing.id == saved?.id)
          ? saved
          : null;
      final basics =
          selected?.basics ??
          existing?.basics ??
          const CampaignBasics('', '', '', '', '', '');
      final previous = selected?.conditions;
      final offer = previous?.compensation ?? existing?.compensation;
      draft =
          selected ??
          CampaignDraft(
            basics,
            id: existing?.id,
            serverVersion: existing?.version,
          );
      compensation = offer?.type ?? CompensationType.cash;
      final deadline = previous?.deadline ?? existing?.deadline;
      final values = {
        'Título': basics.title,
        'Objetivo': basics.objective,
        'Descripción': basics.description,
        'Categoría': basics.category,
        'Público objetivo': basics.audience,
        'Ubicación': basics.location,
        'Cierre de postulaciones': deadline == null
            ? ''
            : displayDate(deadline),
        'Monto': offer?.amount?.toString() ?? '',
        'Moneda': offer?.currency ?? 'PEN',
        'Descripción de la compensación': offer?.description ?? '',
      };
      for (final entry in values.entries) {
        fields[entry.key] = TextEditingController(text: entry.value);
      }
      requirements.addAll(
        (previous?.requirements ?? existing?.requirements ?? []).map(
          _RequirementFields.new,
        ),
      );
      deliveries.addAll(
        (previous?.deliverables ?? existing?.deliverables ?? []).map(
          _DeliveryFields.new,
        ),
      );
      if (requirements.isEmpty) requirements.add(_RequirementFields());
      if (deliveries.isEmpty) deliveries.add(_DeliveryFields());
      setState(() {
        loading = false;
        terms = existing != null || previous != null;
      });
    });
  }

  String value(String label) => fields[label]!.text.trim();

  CampaignBasics get basics => CampaignBasics(
    value('Título'),
    value('Objetivo'),
    value('Descripción'),
    value('Categoría'),
    value('Público objetivo'),
    value('Ubicación'),
  );

  DateTime date(String input) {
    final text = input.trim();
    final parsed = DateTime.tryParse(text);
    if (parsed == null || displayDate(parsed) != text) {
      throw const Failure('Usa el formato AAAA-MM-DD HH:mm para las fechas.');
    }
    return parsed;
  }

  CampaignConditions readConditions() => CampaignConditions(
    [
      for (final r in requirements)
        Requirement(
          r.description.text.trim(),
          r.mandatory,
          r.rule,
          expected: r.rule == RequirementRule.manualConfirmation
              ? null
              : r.rule == RequirementRule.authorizedPlatform
              ? r.expected.text.trim().toLowerCase()
              : r.expected.text.trim(),
        ),
    ],
    [
      for (final d in deliveries)
        Deliverable(
          d.type.text.trim(),
          d.description.text.trim(),
          int.tryParse(d.quantity.text.trim()) ?? 0,
          date(d.deadline.text),
        ),
    ],
    date(value('Cierre de postulaciones')),
    Compensation(
      compensation,
      value('Descripción de la compensación'),
      amount: compensation == CompensationType.cash
          ? num.tryParse(value('Monto'))
          : null,
      currency: compensation == CompensationType.cash
          ? value('Moneda').toUpperCase()
          : null,
    ),
  );

  Future<void> save(PreparationGoal goal) => run(() async {
    final current = draft!;
    try {
      await widget.model.refreshActivity(
        () => widget.model.prepare(
          CampaignDraft(
            basics,
            id: current.id,
            serverVersion: current.serverVersion,
            pendingMetadata: current.pendingMetadata,
            creationKey: current.creationKey,
            startedAt: current.startedAt,
            conditions: goal == PreparationGoal.basics
                ? current.conditions
                : readConditions(),
          ),
          goal,
        ),
      );
    } finally {
      final saved = await widget.model.drafts.load();
      if (saved != null &&
          (saved.id == current.id || current.id == null) &&
          mounted) {
        setState(() => draft = saved);
      }
    }
    if (mounted) {
      notify(context, switch (goal) {
        PreparationGoal.basics => 'Borrador guardado.',
        PreparationGoal.conditions => 'Condiciones guardadas.',
        PreparationGoal.publication => 'Campaña publicada.',
      });
      Navigator.pop(context);
    }
  });

  @override
  void dispose() {
    for (final controller in fields.values) {
      controller.dispose();
    }
    for (final item in requirements) {
      item.dispose();
    }
    for (final item in deliveries) {
      item.dispose();
    }
    super.dispose();
  }

  Entry field(
    String label, {
    int lines = 1,
    bool fixed = false,
    String? hint,
  }) => Entry(
    label,
    fields[label]!,
    lines: lines,
    enabled: !busy && !fixed,
    hint: hint,
  );

  @override
  Widget build(BuildContext context) {
    final locked = draft?.creationKey != null;
    return Screen(
      terms ? 'Condiciones de la campaña' : 'Datos de la campaña',
      children: [
        ...feedback,
        if (!loading && draft?.id != null)
          ActionButton(
            'Cargar versión guardada de la campaña',
            busy
                ? null
                : () => run(() async {
                    final value = await widget.model.campaigns.details(
                      draft!.id!,
                    );
                    final previous = draft!;
                    await widget.model.drafts.save(
                      CampaignDraft(
                        previous.basics,
                        id: value.id,
                        serverVersion: value.version,
                        conditions: previous.conditions,
                      ),
                    );
                    if (context.mounted) {
                      setState(() {
                        draft = CampaignDraft(
                          previous.basics,
                          id: value.id,
                          serverVersion: value.version,
                          conditions: previous.conditions,
                        );
                      });
                      notify(
                        context,
                        'Versión actual cargada. Tus ediciones se conservaron para volver a guardarlas.',
                      );
                    }
                  }),
            secondary: true,
          ),
        if (!loading && !terms) ...[
          for (final label in [
            'Título',
            'Objetivo',
            'Descripción',
            'Categoría',
            'Público objetivo',
            'Ubicación',
          ])
            field(label, fixed: locked, lines: label == 'Descripción' ? 3 : 1),
          ActionButton(
            'Continuar a condiciones',
            busy
                ? null
                : () => run(() async {
                    basics.validate();
                    if (!locked) {
                      final next = CampaignDraft(
                        basics,
                        id: draft?.id,
                        serverVersion: draft?.serverVersion,
                        conditions: draft?.conditions,
                      );
                      await widget.model.drafts.save(next);
                      draft = next;
                    }
                    if (mounted) setState(() => terms = true);
                  }),
          ),
          ActionButton(
            'Guardar borrador',
            busy ? null : () => save(PreparationGoal.basics),
            secondary: true,
          ),
        ],
        if (!loading && terms) ...[
          field('Cierre de postulaciones', hint: 'AAAA-MM-DD HH:mm'),
          for (final r in requirements)
            Panel(
              'Requisito',
              key: ObjectKey(r),
              children: [
                Entry('Descripción', r.description, enabled: !busy),
                SwitchListTile(
                  title: const Text('Obligatorio'),
                  value: r.mandatory,
                  onChanged: busy
                      ? null
                      : (value) => setState(() => r.mandatory = value),
                ),
                DropdownButtonFormField<RequirementRule>(
                  initialValue: r.rule,
                  decoration: const InputDecoration(labelText: 'Regla'),
                  items: const [
                    DropdownMenuItem(
                      value: RequirementRule.manualConfirmation,
                      child: Text('Confirmación manual'),
                    ),
                    DropdownMenuItem(
                      value: RequirementRule.nicheEquals,
                      child: Text('Nicho'),
                    ),
                    DropdownMenuItem(
                      value: RequirementRule.locationEquals,
                      child: Text('Ubicación'),
                    ),
                    DropdownMenuItem(
                      value: RequirementRule.authorizedPlatform,
                      child: Text('Red autorizada'),
                    ),
                  ],
                  onChanged: busy
                      ? null
                      : (rule) => setState(() => r.rule = rule!),
                ),
                if (r.rule != RequirementRule.manualConfirmation)
                  Entry('Valor esperado', r.expected, enabled: !busy),
                TextButton(
                  onPressed: busy
                      ? null
                      : () {
                          setState(() => requirements.remove(r));
                          WidgetsBinding.instance.addPostFrameCallback(
                            (_) => r.dispose(),
                          );
                        },
                  child: const Text('Quitar requisito'),
                ),
              ],
            ),
          ActionButton(
            'Agregar requisito',
            busy
                ? null
                : () => setState(() => requirements.add(_RequirementFields())),
            secondary: true,
          ),
          for (final d in deliveries)
            Panel(
              'Entregable',
              key: ObjectKey(d),
              children: [
                Entry('Tipo de contenido', d.type, enabled: !busy),
                Entry('Descripción', d.description, enabled: !busy),
                Entry(
                  'Cantidad',
                  d.quantity,
                  type: TextInputType.number,
                  enabled: !busy,
                ),
                Entry(
                  'Fecha de entrega',
                  d.deadline,
                  hint: 'AAAA-MM-DD HH:mm',
                  enabled: !busy,
                ),
                if (deliveries.length > 1)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () {
                            setState(() => deliveries.remove(d));
                            WidgetsBinding.instance.addPostFrameCallback(
                              (_) => d.dispose(),
                            );
                          },
                    child: const Text('Quitar entregable'),
                  ),
              ],
            ),
          ActionButton(
            'Agregar entregable',
            busy
                ? null
                : () => setState(() => deliveries.add(_DeliveryFields())),
            secondary: true,
          ),
          Panel(
            'Compensación',
            children: [
              DropdownButtonFormField<CompensationType>(
                initialValue: compensation,
                decoration: const InputDecoration(labelText: 'Tipo'),
                items: [
                  for (final type in CompensationType.values)
                    DropdownMenuItem(
                      value: type,
                      child: Text(
                        type == CompensationType.cash
                            ? 'Dinero'
                            : Compensation(type, '').label,
                      ),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (type) => setState(() => compensation = type!),
              ),
              if (compensation == CompensationType.cash) ...[
                field('Monto'),
                field('Moneda'),
              ],
              field('Descripción de la compensación'),
            ],
          ),
          ActionButton(
            'Publicar campaña',
            busy ? null : () => save(PreparationGoal.publication),
          ),
          ActionButton(
            'Guardar condiciones',
            busy ? null : () => save(PreparationGoal.conditions),
            secondary: true,
          ),
          ActionButton(
            'Volver a datos básicos',
            busy ? null : () => setState(() => terms = false),
            secondary: true,
          ),
        ],
      ],
    );
  }
}

class _RequirementFields {
  _RequirementFields([Requirement? item])
    : description = TextEditingController(text: item?.description ?? ''),
      expected = TextEditingController(text: item?.expected ?? ''),
      rule = item?.rule ?? RequirementRule.manualConfirmation,
      mandatory = item?.mandatory ?? true;
  final TextEditingController description, expected;
  RequirementRule rule;
  bool mandatory;
  void dispose() {
    description.dispose();
    expected.dispose();
  }
}

class _DeliveryFields {
  _DeliveryFields([Deliverable? item])
    : type = TextEditingController(text: item?.type ?? ''),
      description = TextEditingController(text: item?.description ?? ''),
      quantity = TextEditingController(text: item?.quantity.toString() ?? '1'),
      deadline = TextEditingController(
        text: item == null ? '' : displayDate(item.deadline),
      );
  final TextEditingController type, description, quantity, deadline;
  void dispose() {
    for (final controller in [type, description, quantity, deadline]) {
      controller.dispose();
    }
  }
}
