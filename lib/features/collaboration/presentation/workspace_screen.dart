import 'resolution_editor.dart';
import '../../../core/domain/failure.dart';
import '../../../core/application/operation_draft.dart';
import '../../../core/domain/private_asset.dart';
import '../../../core/presentation/asset_picker.dart';

import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/ui.dart';
import '../../../core/presentation/workspace_ui.dart';
import '../application/workspace_actions.dart';
import '../domain/workspace.dart';

class CollaborationWorkspace extends StatelessWidget {
  const CollaborationWorkspace(
    this.repository, {
    super.key,
    required this.brand,
    required this.results,
    required this.compensation,
    this.assets,
    this.drafts,
  });
  final CollaborationRepository repository;
  final PrivateAssetRepository? assets;
  final OperationDrafts? drafts;
  final bool brand;
  final Widget Function(String) results, compensation;

  Future<void> propose(BuildContext context, String application) async {
    try {
      final value = await repository.proposeAgreement(application);
      if (context.mounted) openPage(context, AgreementScreen(this, value.id));
    } on Object catch (error) {
      if (context.mounted) notify(context, errorText(error));
    }
  }

  @override
  Widget build(BuildContext context) => RemoteList<CollaborationRecord>(
    'Colaboraciones',
    (page) => repository.collaborations(page),
    (context, record) => Panel(
      record.terms.title,
      onTap: () => openPage(context, CollaborationScreen(this, record.id)),
      children: [
        Text('${record.terms.brand} × ${record.terms.creator}'),
        Text(statusLabel(record.status)),
        Text('${record.approved} / ${record.required} piezas aprobadas'),
      ],
    ),
    statuses: const [
      'ACTIVE',
      'UNDER_REVIEW',
      'EXPIRED',
      'COMPLETED',
      'DISPUTED',
      'CANCELLED',
    ],
    loadFiltered: (page, status) =>
        repository.collaborations(page, status: status),
    embedded: true,
    actions: [
      if (drafts != null) PendingCollaborationOperations(this),
      ActionButton(
        'Acuerdos',
        () => openPage(
          context,
          RemoteList<Agreement>(
            'Acuerdos',
            (page) => repository.agreements(page),
            statuses: const ['PENDING', 'ACCEPTED', 'REJECTED', 'EXPIRED'],
            loadFiltered: (page, status) =>
                repository.agreements(page, status: status),
            (context, agreement) => Panel(
              agreement.terms.title,
              children: [Text(statusLabel(agreement.status))],
              onTap: () =>
                  openPage(context, AgreementScreen(this, agreement.id)),
            ),
          ),
        ),
        secondary: true,
      ),
      ActionButton(
        'Historial',
        () => openPage(
          context,
          RemoteList<CollaborationRecord>(
            'Historial',
            (page) => repository.collaborations(page, history: true),
            statuses: const [
              'ACTIVE',
              'UNDER_REVIEW',
              'EXPIRED',
              'COMPLETED',
              'DISPUTED',
              'CANCELLED',
            ],
            loadFiltered: (page, status) =>
                repository.collaborations(page, status: status, history: true),
            (context, record) => Panel(
              record.terms.title,
              children: [Text(statusLabel(record.status))],
              onTap: () =>
                  openPage(context, CollaborationScreen(this, record.id)),
            ),
          ),
        ),
        secondary: true,
      ),
    ],
  );
}

class AgreementScreen extends StatefulWidget {
  const AgreementScreen(this.workspace, this.id, {super.key});
  final CollaborationWorkspace workspace;
  final String id;
  @override
  State<AgreementScreen> createState() => _AgreementScreenState();
}

class _AgreementScreenState extends State<AgreementScreen>
    with FormStateActions<AgreementScreen> {
  CollaborationRepository get repo => widget.workspace.repository;
  late Future<Agreement> value = repo.agreement(widget.id);
  void reload() => setState(() {
    value = repo.agreement(widget.id);
  });
  Future<void> decide(Agreement agreement, bool accept) => run(() async {
    final result = await repo.decideAgreement(agreement, accept);
    if (mounted) {
      setState(() {
        value = Future.value(result);
      });
    }
  });
  @override
  Widget build(BuildContext context) => Screen(
    'Acuerdo',
    children: [
      ...feedback,
      AsyncContent(
        value,
        (agreement) => [
          Panel(
            agreement.terms.title,
            children: [
              Text('${agreement.terms.brand} × ${agreement.terms.creator}'),
              Text(agreement.terms.objective),
              Text(agreement.terms.proposal),
              Text(agreement.terms.compensation),
              Text(statusLabel(agreement.status)),
              Text(
                'Aceptar hasta ${displayDate(agreement.terms.acceptanceDeadline)}',
              ),
              for (final piece in agreement.terms.pieces)
                Text(
                  '${piece.quantity} × ${piece.title} · ${piece.description}\n${displayDate(piece.deadline)}',
                ),
            ],
          ),
          if (agreement.actions.contains('ACCEPT_TERMS'))
            ActionButton(
              'Aceptar condiciones',
              busy ? null : () => decide(agreement, true),
            ),
          if (agreement.actions.contains('REJECT_TERMS'))
            ActionButton(
              'Rechazar condiciones',
              busy ? null : () => decide(agreement, false),
              secondary: true,
            ),
          if (agreement.collaborationId case final id?)
            ActionButton(
              'Ver colaboración',
              () =>
                  openPage(context, CollaborationScreen(widget.workspace, id)),
            ),
          if (agreement.status == 'ACCEPTED' &&
                  agreement.collaborationId == null ||
              agreement.actions.contains('CREATE_COLLABORATION') ||
              agreement.actions.contains('RECOVER_COLLABORATION'))
            ActionButton(
              'Iniciar colaboración',
              busy
                  ? null
                  : () => run(() async {
                      final record = await repo.recover(agreement.id);
                      if (context.mounted) {
                        openPage(
                          context,
                          CollaborationScreen(widget.workspace, record.id),
                        );
                      }
                    }),
            ),
        ],
        retry: reload,

        load: () => repo.agreement(widget.id),
        autoRefresh: !busy,
      ),
    ],
  );
}

class CollaborationScreen extends StatefulWidget {
  const CollaborationScreen(this.workspace, this.id, {super.key});
  final CollaborationWorkspace workspace;
  final String id;
  @override
  State<CollaborationScreen> createState() => _CollaborationScreenState();
}

class _CollaborationScreenState extends State<CollaborationScreen> {
  late Future<CollaborationRecord> value = widget.workspace.repository
      .collaboration(widget.id);
  void reload() => setState(() {
    value = widget.workspace.repository.collaboration(widget.id);
  });
  @override
  Widget build(BuildContext context) {
    final workspace = widget.workspace;
    return Screen(
      'Detalle de colaboración',
      children: [
        AsyncContent(
          value,
          (record) => [
            Panel(
              record.terms.title,
              tint: true,
              children: [
                Text('${record.terms.brand} × ${record.terms.creator}'),
                Text(statusLabel(record.status)),
                Text(
                  '${record.approved} / ${record.required} aprobadas · ${record.incidents} incidencias abiertas',
                ),
              ],
            ),
            for (final obligation in record.obligations)
              Panel(
                obligation.type,
                children: [
                  Text(obligation.description),
                  Text('Entrega · ${displayDate(obligation.deadline)}'),
                  Text(
                    '${obligation.approved} aprobadas de ${obligation.required}',
                  ),
                  if (obligation.overdue) const Text('Plazo vencido'),
                  if (record.actions.contains('SUBMIT_DELIVERABLE') &&
                      obligation.submitted < obligation.required)
                    ActionButton(
                      'Presentar entrega',
                      () => editOperation(
                        context,
                        contentForm(workspace, record.id, obligation.id, null),
                        reload,
                      ),
                    ),
                ],
              ),
            ActionButton(
              'Entregas y versiones',
              () => openPage(
                context,
                RemoteList<DeliveryRecord>(
                  'Entregas',
                  (page) => workspace.repository.deliveries(record.id, page),
                  statuses: const [
                    'PENDING_VALIDATION',
                    'APPROVED',
                    'REJECTED',
                  ],
                  loadFiltered: (page, status) => workspace.repository
                      .deliveries(record.id, page, status: status),
                  (context, delivery) => Panel(
                    'Pieza ${delivery.revision}',
                    children: [
                      Text(statusLabel(delivery.status)),
                      Text(displayDate(delivery.submittedAt)),
                    ],
                    onTap: () => openPage(
                      context,
                      DeliveryScreen(workspace, delivery.id),
                    ),
                  ),
                ),
              ),
              secondary: true,
            ),
            ActionButton(
              'Incidencias',
              () => openPage(
                context,
                RemoteList<IncidentRecord>(
                  'Incidencias',
                  (page) => workspace.repository.incidents(record.id, page),
                  statuses: const ['OPEN', 'RESOLUTION_PROPOSED', 'RESOLVED'],
                  loadFiltered: (page, status) => workspace.repository
                      .incidents(record.id, page, status: status),
                  (context, incident) => Panel(
                    incident.description,
                    children: [Text(statusLabel(incident.status))],
                    onTap: () => openPage(
                      context,
                      IncidentScreen(workspace, incident.id),
                    ),
                  ),
                  actions: [
                    if (record.canOpenIncident)
                      ActionButton(
                        'Registrar incidencia',
                        () => editOperation(
                          context,
                          OperationForm(
                            'Registrar incidencia',
                            const {
                              'category': 'Categoría (CONDITIONS, DELIVERABLE, COMPENSATION, OTHER)',
                              'description': 'Descripción',
                              'evidence':
                                  'Enlaces HTTPS de evidencia (uno por línea)',
                            },
                            (fields, requestId) async {
                              final actions = WorkspaceActions(
                                workspace.repository,
                              );
                              actions.validateDescription(
                                fields['description']!,
                              );
                              final evidence = [
                                for (final line
                                    in fields['evidence']!
                                        .split('\n')
                                        .where(
                                          (line) => line.trim().isNotEmpty,
                                        ))
                                  ContentReference(url: line.trim()),
                                for (final id
                                    in fields['_assets']!
                                        .split(',')
                                        .where((id) => id.isNotEmpty))
                                  ContentReference(assetId: id),
                              ];
                              actions.validateEvidence(evidence);
                              await workspace.repository.openIncident(
                                record.id,
                                fields['category']!,
                                fields['description']!,
                                evidence,
                                requestId,
                              );
                            },
                            drafts: workspace.drafts,
                            operationKey: '${record.id}/incident',
                            assetRepository: workspace.assets,
                            assetPath:
                                'collaborations/${record.id}/incident-assets',
                            choices: const {
                              'category': {
                                'CONDITIONS': 'Condiciones',
                                'DELIVERABLE': 'Entrega',
                                'COMPENSATION': 'Compensación',
                                'OTHER': 'Otro',
                              },
                            },
                          ),
                          reload,
                        ),
                      ),
                  ],
                ),
              ),
              secondary: true,
            ),
            ActionButton(
              'Ver compensación',
              () => openPage(context, workspace.compensation(record.id)),
              secondary: true,
            ),
            ActionButton(
              'Ver resultados',
              () => openPage(context, workspace.results(record.id)),
              secondary: true,
            ),
            ActionButton(
              'Historial de actividad',
              () => openPage(
                context,
                RemoteList<HistoryEvent>(
                  'Actividad',
                  (page) => workspace.repository.timeline(record.id, page),
                  (context, event) => Panel(
                    statusLabel(event.type),
                    children: [
                      Text(displayDate(event.time)),
                      for (final entry in event.details.entries)
                        if ([
                          'reason',
                          'status',
                          'outcome',
                          'decision',
                          'late',
                          'pieceNumber',
                          'revision',
                        ].contains(entry.key))
                          Text(
                            '${statusLabel(entry.key)} · ${statusLabel(entry.value.toString())}',
                          ),
                    ],
                  ),
                ),
              ),
              secondary: true,
            ),
          ],
          retry: reload,

          load: () => widget.workspace.repository.collaboration(widget.id),
        ),
      ],
    );
  }
}

OperationForm contentForm(
  CollaborationWorkspace workspace,
  String collaboration,
  String obligation,
  DeliveryRecord? delivery,
) => OperationForm(
  delivery == null ? 'Presentar entrega' : 'Presentar corrección',
  {
    'contentAsset': 'Contenido: enlace o archivo',
    'content': 'Enlace HTTPS del contenido',
    if (delivery?.content.evidence.any((ref) => ref.assetId != null) ?? false)
      'previousEvidence': 'Archivos de evidencia de la versión anterior',
    'evidence': 'Enlaces HTTPS de evidencia (uno por línea)',
    'notes': 'Notas',
  },
  (fields, requestId) async {
    final selectedAsset = fields['contentAsset']!;
    final uploaded = fields['_assets']!
        .split(',')
        .where((id) => id.isNotEmpty)
        .toList();
    if (selectedAsset.isNotEmpty &&
        !uploaded.contains(selectedAsset) &&
        selectedAsset != delivery?.content.content.assetId) {
      throw const Failure('Selecciona un archivo de contenido disponible.');
    }
    final reference = selectedAsset.isEmpty
        ? ContentReference(url: fields['content'])
        : ContentReference(assetId: selectedAsset);
    final content = DeliveryContent(reference, [
      if (fields['previousEvidence'] == 'KEEP')
        for (final old in delivery?.content.evidence ?? <ContentReference>[])
          if (old.assetId != null && old.assetId != reference.assetId) old,
      for (final line
          in fields['evidence']!
              .split('\n')
              .where((line) => line.trim().isNotEmpty))
        if (line.trim() != reference.url) ContentReference(url: line.trim()),
      for (final id in uploaded)
        if (id != reference.assetId) ContentReference(assetId: id),
    ], fields['notes']!);
    WorkspaceActions(workspace.repository).validateContent(content);
    if (delivery == null) {
      await workspace.repository.submit(
        collaboration,
        obligation,
        content,
        requestId,
      );
    } else {
      await workspace.repository.revise(delivery, content, requestId);
    }
  },
  drafts: workspace.drafts,
  operationKey: delivery == null
      ? '$collaboration/delivery/$obligation'
      : '$collaboration/revision/${delivery.id}',
  assetRepository: workspace.assets,
  assetPath: 'collaborations/$collaboration/assets',
  assetChoiceFields: const {'contentAsset'},
  choices: {
    'contentAsset': {
      '': 'Enlace HTTPS',
      ?delivery?.content.content.assetId: 'Archivo de la versión anterior',
    },
    'previousEvidence': const {
      'KEEP': 'Mantener archivos anteriores',
      'REMOVE': 'Quitar archivos anteriores',
    },
  },
  initial: {
    'contentAsset': delivery?.content.content.assetId ?? '',
    'previousEvidence': 'KEEP',
    'content': delivery?.content.content.url ?? '',
    'evidence':
        delivery?.content.evidence
            .where((r) => r.url != null)
            .map((r) => r.url!)
            .join('\n') ??
        '',
    'notes': delivery?.content.notes ?? '',
  },
);

class DeliveryScreen extends StatefulWidget {
  const DeliveryScreen(this.workspace, this.id, {super.key});
  final CollaborationWorkspace workspace;
  final String id;
  @override
  State<DeliveryScreen> createState() => _DeliveryScreenState();
}

class _DeliveryScreenState extends State<DeliveryScreen> {
  late Future<DeliveryRecord> value = widget.workspace.repository.delivery(
    widget.id,
  );
  void reload() => setState(() {
    value = widget.workspace.repository.delivery(widget.id);
  });
  @override
  Widget build(BuildContext context) => Screen(
    'Detalle de entrega',
    children: [
      AsyncContent(
        value,
        (delivery) => [
          Panel(
            'Versión ${delivery.revision}',
            children: [
              Text(statusLabel(delivery.status)),
              Text(displayDate(delivery.submittedAt)),
              if (delivery.late) const Text('Entrega fuera de plazo'),
              AssetReference(
                widget.workspace.assets,
                'collaboration-assets',
                url: delivery.content.content.url,
                id: delivery.content.content.assetId,
              ),
              Text(delivery.content.notes),
              for (final reference in delivery.content.evidence)
                AssetReference(
                  widget.workspace.assets,
                  'collaboration-assets',
                  url: reference.url,
                  id: reference.assetId,
                ),
              if (delivery.observations != null) Text(delivery.observations!),
            ],
          ),
          if (delivery.actions.contains('SUBMIT_REVISION'))
            ActionButton(
              'Presentar corrección',
              () => editOperation(
                context,
                contentForm(
                  widget.workspace,
                  delivery.collaborationId,
                  delivery.obligationId,
                  delivery,
                ),
                reload,
              ),
            ),
          for (final action in const {
            'APPROVE': 'Aprobar entrega',
            'REJECT': 'Solicitar corrección',
          }.entries)
            if (delivery.actions.contains(action.key) ||
                delivery.actions.contains(
                  action.key == 'APPROVE'
                      ? 'APPROVE_DELIVERABLE'
                      : 'REJECT_DELIVERABLE',
                ))
              ActionButton(
                action.value,
                () => editOperation(
                  context,
                  OperationForm(
                    action.value,
                    {
                      'observations': 'Observaciones',
                      if (action.key == 'REJECT')
                        'deadline': 'Plazo de corrección (AAAA-MM-DD HH:mm)',
                    },
                    (fields, requestId) async {
                      final observations = fields['observations']!;
                      if (action.key == 'REJECT') {
                        WorkspaceActions(widget.workspace.repository)
                            .validateDescription(observations);
                      }
                      await widget.workspace.repository.review(
                        delivery,
                        action.key == 'APPROVE',
                        observations,
                        fields['deadline']?.isNotEmpty == true
                            ? inputDate(fields['deadline']!)
                            : null,
                        requestId,
                      );
                    },
                    drafts: widget.workspace.drafts,
                    operationKey:
                        '${delivery.collaborationId}/review/${delivery.id}/${action.key}',
                  ),
                  reload,
                ),
                secondary: true,
              ),
          ActionButton(
            'Historial de versiones',
            () => openPage(
              context,
              DeliveryVersions(
                widget.workspace.repository,
                delivery,
                assets: widget.workspace.assets,
              ),
            ),
            secondary: true,
          ),
        ],
        retry: reload,

        load: () => widget.workspace.repository.delivery(widget.id),
      ),
    ],
  );
}

class DeliveryVersions extends StatefulWidget {
  const DeliveryVersions(
    this.repository,
    this.delivery, {
    super.key,
    this.assets,
  });
  final CollaborationRepository repository;
  final DeliveryRecord delivery;
  final PrivateAssetRepository? assets;
  @override
  State<DeliveryVersions> createState() => _DeliveryVersionsState();
}

class _DeliveryVersionsState extends State<DeliveryVersions> {
  int page = 0;
  late Future<PagedResult<DeliveryRecord>> items = widget.repository.revisions(
    widget.delivery,
    page,
  );
  void reload() => setState(() {
    items = widget.repository.revisions(widget.delivery, page);
  });
  @override
  Widget build(BuildContext context) => Screen(
    'Versiones',
    children: [
      AsyncContent(
        items,
        (values) => [
          for (final value in values.items)
            Panel(
              'Versión ${value.revision}',
              children: [
                Text(displayDate(value.submittedAt)),
                AssetReference(
                  widget.assets,
                  'collaboration-assets',
                  url: value.content.content.url,
                  id: value.content.content.assetId,
                ),
                for (final ref in value.content.evidence)
                  AssetReference(
                    widget.assets,
                    'collaboration-assets',
                    url: ref.url,
                    id: ref.assetId,
                  ),
                Text(statusLabel(value.status)),
                if (value.correctionDeadline != null)
                  Text(
                    'Plazo de corrección: ${displayDate(value.correctionDeadline)}',
                  ),
                if (value.late) const Text('Entrega fuera de plazo'),
                for (final extension in value.extensions)
                  Text(
                    'Ampliación: ${displayDate(extension.previousDeadline)} → ${displayDate(extension.deadline)} · aceptada ${displayDate(extension.acceptedAt)}',
                  ),
                Text(value.content.notes),
                if (value.observations != null) Text(value.observations!),
              ],
            ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: page == 0
                    ? null
                    : () {
                        page--;
                        reload();
                      },
                child: const Text('Anterior'),
              ),
              OutlinedButton(
                onPressed: !values.hasNext
                    ? null
                    : () {
                        page++;
                        reload();
                      },
                child: const Text('Siguiente'),
              ),
            ],
          ),
        ],
        retry: reload,

        load: () => widget.repository.revisions(widget.delivery, page),
      ),
    ],
  );
}

class IncidentScreen extends StatefulWidget {
  const IncidentScreen(this.workspace, this.id, {super.key});
  final CollaborationWorkspace workspace;
  final String id;
  @override
  State<IncidentScreen> createState() => _IncidentScreenState();
}

class _IncidentScreenState extends State<IncidentScreen> {
  late Future<IncidentRecord> value = widget.workspace.repository.incident(
    widget.id,
  );
  void reload() => setState(() {
    value = widget.workspace.repository.incident(widget.id);
  });
  @override
  Widget build(BuildContext context) => Screen(
    'Incidencia',
    children: [
      AsyncContent(
        value,
        (incident) => [
          Panel(
            statusLabel(incident.category),
            children: [
              Text(incident.description),
              Text(statusLabel(incident.status)),
              for (final reference in incident.evidence)
                AssetReference(
                  widget.workspace.assets,
                  'collaboration-assets',
                  url: reference.url,
                  id: reference.assetId,
                ),
            ],
          ),
          if (incident.resolution case final resolution?)
            Panel(
              'Propuesta de resolución',
              children: [
                Text(statusLabel(resolution.outcome)),
                Text(resolution.description),
                Text(statusLabel(resolution.status)),
                for (final reference in resolution.evidence)
                  AssetReference(
                    widget.workspace.assets,
                    'collaboration-assets',
                    url: reference.url,
                    id: reference.assetId,
                  ),
              ],
            ),
          if (incident.actions.contains('PROPOSE_RESOLUTION'))
            ActionButton('Proponer resolución', () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ResolutionEditor(widget.workspace, incident),
                ),
              );
              if (context.mounted) reload();
            }),
          ActionButton(
            'Historial de resoluciones',
            () => openPage(
              context,
              RemoteList<ResolutionRecord>(
                'Resoluciones',
                (page) =>
                    widget.workspace.repository.resolutions(incident.id, page),
                (context, value) => Panel(
                  statusLabel(value.outcome),
                  children: [
                    Text(value.description),
                    Text(statusLabel(value.status)),
                    for (final ref in value.evidence)
                      AssetReference(
                        widget.workspace.assets,
                        'collaboration-assets',
                        url: ref.url,
                        id: ref.assetId,
                      ),
                  ],
                ),
              ),
            ),
            secondary: true,
          ),
          for (final decision in const {
            'ACCEPT': 'Aceptar resolución',
            'REJECT': 'Rechazar resolución',
            'WITHDRAW': 'Retirar propuesta',
          }.entries)
            if (incident.resolution != null &&
                (incident.actions.contains('${decision.key}_RESOLUTION') ||
                    incident.actions.contains(decision.key)))
              ActionButton(
                decision.value,
                () => editOperation(
                  context,
                  OperationForm(
                    decision.value,
                    const {'reason': 'Motivo'},
                    (fields, requestId) async {
                      await widget.workspace.repository.decideResolution(
                        incident,
                        decision.key,
                        fields['reason']!,
                        requestId,
                      );
                    },
                    drafts: widget.workspace.drafts,
                    operationKey:
                        '${incident.collaborationId}/decision/${incident.id}/${incident.resolution!.id}/${decision.key}',
                  ),
                  reload,
                ),
                secondary: true,
              ),
        ],
        retry: reload,

        load: () => widget.workspace.repository.incident(widget.id),
      ),
    ],
  );
}

class PendingCollaborationOperations extends StatelessWidget {
  const PendingCollaborationOperations(this.workspace, {super.key});
  final CollaborationWorkspace workspace;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: workspace.drafts!,
    builder: (context, _) => Column(
      children: [
        for (final entry in workspace.drafts!.pending)
          Panel(
            entry.value.title,
            children: [
              const Notice(
                'Operación sin confirmar. Puedes consultar el estado o recuperar el mismo envío.',
              ),
              ActionButton(
                'Recuperar operación',
                () => openPage(
                  context,
                  RecoverCollaborationOperation(entry.value),
                ),
              ),
              ActionButton(
                'Consultar colaboración',
                () => openPage(
                  context,
                  CollaborationScreen(workspace, entry.key.split('/').first),
                ),
                secondary: true,
              ),
            ],
          ),
      ],
    ),
  );
}

class RecoverCollaborationOperation extends StatefulWidget {
  const RecoverCollaborationOperation(this.operation, {super.key});
  final OperationDraft operation;
  @override
  State<RecoverCollaborationOperation> createState() =>
      _RecoverCollaborationOperationState();
}

class _RecoverCollaborationOperationState
    extends State<RecoverCollaborationOperation>
    with FormStateActions<RecoverCollaborationOperation> {
  @override
  Widget build(BuildContext context) => Screen(
    widget.operation.title,
    children: [
      ...feedback,
      const Notice(
        'Se recuperará la misma operación con los datos y la versión originales.',
      ),
      ActionButton(
        'Reintentar la misma operación',
        busy
            ? null
            : () => run(() async {
                await widget.operation.retry();
                if (context.mounted) Navigator.pop(context);
              }),
      ),
    ],
  );
}
