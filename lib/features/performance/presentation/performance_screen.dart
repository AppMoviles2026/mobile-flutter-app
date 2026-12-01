import 'package:material_ui/material_ui.dart';

import '../../../core/domain/failure.dart';
import '../../../core/presentation/asset_picker.dart';
import '../../../core/presentation/ui.dart';
import '../../../core/presentation/workspace_ui.dart';
import '../application/performance_inputs.dart';
import '../application/performance_workspace.dart';
import '../domain/reports.dart';
import 'performance_editors.dart';
import 'performance_links.dart';

const metricLabels = {
  'REACH': 'Alcance',
  'IMPRESSIONS': 'Impresiones',
  'VIEWS': 'Visualizaciones',
  'LIKES': 'Me gusta',
  'COMMENTS': 'Comentarios',
  'SHARES': 'Compartidos',
  'ENGAGEMENT': 'Interacciones',
  'CONVERSIONS': 'Conversiones declaradas',
  'CLICKS': 'Clics',
  'INQUIRIES': 'Consultas',
  'CODEREDEMPTIONS': 'Canjes de código',
};
List<Widget> metricRows(Map<String, int> metrics) => [
  for (final entry in metrics.entries)
    Text(
      '${metricLabels[entry.key.toUpperCase()] ?? entry.key} · ${entry.value}',
    ),
];
List<Widget> snapshotFacts(MetricsSnapshot snapshot) => [
  Text('Fuente · ${statusLabel(snapshot.source)} · ${snapshot.provider}'),
  Text(
    'Periodo · ${displayDate(snapshot.start)} — ${displayDate(snapshot.end)}',
  ),
  Text('Ventana · ${statusLabel(snapshot.periodKind)}'),
  Text('Capturada ${displayDate(snapshot.capturedAt)}'),
  ...metricRows(snapshot.metrics),
];

class PerformanceAccess extends StatefulWidget {
  const PerformanceAccess(
    this.workspace,
    this.collaboration,
    this.builder, {
    super.key,
  });
  final PerformanceWorkspace workspace;
  final String collaboration;
  final Widget Function(bool) builder;
  @override
  State<PerformanceAccess> createState() => _PerformanceAccessState();
}

class _PerformanceAccessState extends State<PerformanceAccess> {
  late Future<bool> access = load();
  Future<bool> load() async =>
      (await widget.workspace.access(widget.collaboration)).status !=
      'CANCELLED';
  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: access,
    builder: (context, state) {
      if (state.connectionState != ConnectionState.done) {
        return const Screen(
          'Resultados',
          children: [LinearProgressIndicator()],
        );
      }
      if (state.hasError) {
        return Screen(
          'Resultados',
          children: [
            Notice(
              errorText(state.error!),
              error: true,
              retry: () => setState(() {
                access = load();
              }),
            ),
          ],
        );
      }
      return widget.builder(state.data!);
    },
  );
}

class PendingPerformancePanel extends StatefulWidget {
  const PendingPerformancePanel(this.workspace, this.reload, {super.key});
  final PerformanceWorkspace workspace;
  final VoidCallback reload;
  @override
  State<PendingPerformancePanel> createState() =>
      _PendingPerformancePanelState();
}

class _PendingPerformancePanelState extends State<PendingPerformancePanel>
    with FormStateActions<PendingPerformancePanel> {
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.workspace.drafts,
    builder: (context, _) => Column(
      children: [
        for (final entry in widget.workspace.drafts.pending)
          Panel(
            entry.value.title,
            children: [
              const Notice(
                'Operación sin confirmar. Se conserva el mismo envío para recuperarlo.',
              ),
              ...feedback,
              ActionButton(
                'Recuperar operación de resultados',
                busy || entry.value.running != null
                    ? null
                    : () => run(() async {
                        try {
                          await entry.value.retry();
                        } finally {
                          if (mounted) widget.reload();
                        }
                      }),
              ),
            ],
          ),
      ],
    ),
  );
}

class PerformanceScreen extends StatefulWidget {
  const PerformanceScreen(this.workspace, this.collaboration, {super.key});
  final PerformanceWorkspace workspace;
  final String collaboration;
  @override
  State<PerformanceScreen> createState() => _PerformanceScreenState();
}

class _PerformanceScreenState extends State<PerformanceScreen> {
  int page = 0;
  late Future<(bool, MetricsReport)> report = load();
  Future<(bool, MetricsReport)> load() async {
    final record = await widget.workspace.access(widget.collaboration);
    final data = await widget.workspace.repository.metrics(
      widget.collaboration,
      page,
    );
    return (record.status != 'CANCELLED', data);
  }

  void reload() => setState(() {
    report = load();
  });
  @override
  Widget build(BuildContext context) => Screen(
    'Resultados',
    children: [
      PendingPerformancePanel(widget.workspace, reload),
      AsyncContent(
        report,
        (data) {
          final writable = data.$1, value = data.$2;
          return [
            if (!writable)
              const Notice(
                'Solo consulta. Esta colaboración no permite operaciones de escritura.',
              ),
            Panel(
              'Métricas automáticas',
              children: [
                Text(statusLabel(value.availability)),
                Text('${value.availablePublications} publicaciones con datos'),
                Text('${value.evidenceCount} evidencias manuales'),
              ],
            ),
            for (final publication in value.publications.items)
              Panel(
                '${publication.platform} · ${publication.postId}',
                children: [
                  Text(statusLabel(publication.availability)),
                  if (!publication.appliesToCurrentContent)
                    const Notice(
                      'Estos datos corresponden a una versión anterior del contenido.',
                    ),
                  if (publication.lastRefresh case final refresh?)
                    Text(
                      'Última consulta · ${statusLabel(refresh.status)} · ${displayDate(refresh.checkedAt)}',
                    ),
                  for (final binding in publication.bindings)
                    AssetReference(
                      widget.workspace.assets,
                      'performance-assets',
                      url: binding.url,
                    ),
                  if (publication.snapshot case final snapshot?)
                    ...snapshotFacts(snapshot),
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
                  onPressed: value.publications.hasNext
                      ? () {
                          page++;
                          reload();
                        }
                      : null,
                  child: const Text('Siguiente'),
                ),
              ],
            ),
            if (writable)
              ActionButton(
                'Consultar métricas de TikTok',
                () => editOperation(
                  context,
                  MetricsEditor(widget.workspace, widget.collaboration),
                  reload,
                ),
              ),
          ];
        },
        retry: reload,
        load: load,
      ),
      ActionButton(
        'Evidencia manual',
        () => openPage(
          context,
          EvidenceList(widget.workspace, widget.collaboration),
        ),
        secondary: true,
      ),
      ActionButton(
        'Atribución',
        () => openPage(
          context,
          AttributionScreen(widget.workspace, widget.collaboration),
        ),
        secondary: true,
      ),
      ActionButton(
        'Historial de métricas',
        () => openPage(
          context,
          RemoteList<MetricsSnapshot>(
            'Capturas',
            (page) => widget.workspace.repository.snapshots(
              widget.collaboration,
              page,
            ),
            (_, snapshot) =>
                Panel('Captura de métricas', children: snapshotFacts(snapshot)),
          ),
        ),
        secondary: true,
      ),
    ],
  );
}

class EvidenceList extends StatefulWidget {
  const EvidenceList(this.workspace, this.collaboration, {super.key});
  final PerformanceWorkspace workspace;
  final String collaboration;
  @override
  State<EvidenceList> createState() => _EvidenceListState();
}

class _EvidenceListState extends State<EvidenceList> {
  int revision = 0;
  void reload() => setState(() {
    revision++;
  });
  @override
  Widget build(BuildContext context) => PerformanceAccess(
    widget.workspace,
    widget.collaboration,
    (writable) => RemoteList<PerformanceEvidence>(
      'Evidencia manual',
      (page) =>
          widget.workspace.repository.evidence(widget.collaboration, page),
      (context, evidence) => Panel(
        evidence.description,
        children: [
          Text(statusLabel(evidence.status)),
          Text('Fuente · ${statusLabel(evidence.source)}'),
          if (evidence.demonstration) const Text('Demostración'),
        ],
        onTap: () => editOperation(
          context,
          EvidenceScreen(widget.workspace, widget.collaboration, evidence.id),
          reload,
        ),
      ),
      key: ValueKey(revision),
      statuses: const ['UNVERIFIED', 'VERIFIED', 'REJECTED'],
      loadFiltered: (page, status) => widget.workspace.repository.evidence(
        widget.collaboration,
        page,
        status: status,
      ),
      actions: [
        PendingPerformancePanel(widget.workspace, reload),
        if (!writable) const Notice('Solo consulta.'),
        if (writable && !widget.workspace.brand)
          ActionButton(
            'Registrar evidencia',
            () => editOperation(
              context,
              EvidenceEditor(widget.workspace, widget.collaboration),
              reload,
            ),
          ),
      ],
    ),
  );
}

class EvidenceScreen extends StatefulWidget {
  const EvidenceScreen(
    this.workspace,
    this.collaboration,
    this.id, {
    super.key,
  });
  final PerformanceWorkspace workspace;
  final String collaboration, id;
  @override
  State<EvidenceScreen> createState() => _EvidenceScreenState();
}

class _EvidenceScreenState extends State<EvidenceScreen> {
  late Future<(bool, PerformanceEvidence)> value = load();
  Future<(bool, PerformanceEvidence)> load() async {
    final record = await widget.workspace.access(widget.collaboration);
    final evidence = await widget.workspace.repository.evidenceDetail(
      widget.id,
    );
    if (evidence.collaboration != widget.collaboration) {
      throw const Failure('La evidencia no corresponde a esta colaboración.');
    }
    return (record.status != 'CANCELLED', evidence);
  }

  void reload() => setState(() {
    value = load();
  });
  @override
  Widget build(BuildContext context) => Screen(
    'Detalle de evidencia',
    children: [
      PendingPerformancePanel(widget.workspace, reload),
      AsyncContent(
        value,
        (data) {
          final writable = data.$1, evidence = data.$2;
          return [
            Panel(
              evidence.description,
              children: [
                Text(statusLabel(evidence.status)),
                Text('Fuente · ${statusLabel(evidence.source)}'),
                if (evidence.demonstration) const Text('Demostración'),
                Text('Observada ${displayDate(evidence.observedAt)}'),
                Text(
                  '${displayDate(evidence.start)} — ${displayDate(evidence.end)}',
                ),
                if (evidence.submittedAt != null)
                  Text('Registrada ${displayDate(evidence.submittedAt)}'),
                if (evidence.reviewedAt != null)
                  Text('Revisada ${displayDate(evidence.reviewedAt)}'),
                ...metricRows(evidence.metrics),
                for (final ref in evidence.references)
                  AssetReference(
                    widget.workspace.assets,
                    'performance-assets',
                    url: ref.url,
                    id: ref.assetId,
                  ),
                if (evidence.observations != null) Text(evidence.observations!),
              ],
            ),
            if (!writable) const Notice('Solo consulta.'),
            if (widget.workspace.brand &&
                writable &&
                evidence.status == 'UNVERIFIED')
              for (final verified in [true, false])
                ActionButton(
                  verified ? 'Verificar evidencia' : 'Rechazar evidencia',
                  () => editOperation(
                    context,
                    OperationForm(
                      verified ? 'Verificar evidencia' : 'Rechazar evidencia',
                      const {'observations': 'Observaciones'},
                      (fields, request) async {
                        final notes = fields['observations']!;
                        if (notes.length > 2000 ||
                            (!verified && notes.isEmpty)) {
                          throw const Failure(
                            'Escribe observaciones de hasta 2000 caracteres; son obligatorias al rechazar.',
                          );
                        }
                        await widget.workspace.write(
                          widget.collaboration,
                          request,
                          () async {
                            await widget.workspace.repository.reviewEvidence(
                              evidence,
                              verified,
                              notes,
                              request,
                            );
                          },
                          asBrand: true,
                        );
                      },
                      drafts: widget.workspace.drafts,
                      operationKey:
                          '${widget.collaboration}/review/${evidence.id}/$verified',
                    ),
                    reload,
                  ),
                  secondary: !verified,
                ),
          ];
        },
        retry: reload,
        load: load,
      ),
    ],
  );
}

class AttributionScreen extends StatefulWidget {
  const AttributionScreen(this.workspace, this.collaboration, {super.key});
  final PerformanceWorkspace workspace;
  final String collaboration;
  @override
  State<AttributionScreen> createState() => _AttributionScreenState();
}

class _AttributionScreenState extends State<AttributionScreen>
    with FormStateActions<AttributionScreen> {
  final start = TextEditingController(), end = TextEditingController();
  DateTime? from, to;
  int page = 0;
  late Future<(bool, AttributionReport)> value = load();
  Future<(bool, AttributionReport)> load() async {
    final record = await widget.workspace.access(widget.collaboration);
    final report = await widget.workspace.repository.attribution(
      widget.collaboration,
      page,
      start: from,
      end: to,
    );
    return (
      record.status != 'CANCELLED' &&
          report.availability != 'COLLABORATION_CANCELLED',
      report,
    );
  }

  void reload() => setState(() {
    value = load();
  });
  void filter() {
    try {
      final a = start.text.trim(), b = end.text.trim();
      if (a.isEmpty != b.isEmpty) {
        throw const Failure('Completa ambas fechas o deja ambas vacías.');
      }
      final nextFrom = a.isEmpty ? null : inputDate(a),
          nextTo = b.isEmpty ? null : inputDate(b);
      if (nextFrom != null && nextTo != null) {
        PerformanceInputs.period(nextFrom, nextTo);
      }
      from = nextFrom;
      to = nextTo;
      page = 0;
      error = null;
      reload();
    } on Object catch (failure) {
      setState(() {
        error = errorText(failure);
      });
    }
  }

  @override
  void dispose() {
    start.dispose();
    end.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Screen(
    'Atribución',
    children: [
      PendingPerformancePanel(widget.workspace, reload),
      ...feedback,
      Entry('Desde, inclusive (AAAA-MM-DD HH:mm)', start),
      Entry('Hasta, exclusivo (AAAA-MM-DD HH:mm)', end),
      ActionButton('Aplicar periodo', filter, secondary: true),
      ActionButton('Usar periodo completo', () {
        start.clear();
        end.clear();
        filter();
      }, secondary: true),
      AsyncContent(
        value,
        (data) {
          final writable = data.$1, report = data.$2;
          return [
            if (!writable) const Notice('Solo consulta.'),
            Panel(
              'Resultados estimados',
              children: [
                Text(statusLabel(report.availability)),
                Text(report.warning),
                Text(
                  '${displayDate(report.start)} — ${displayDate(report.end)} · fin exclusivo',
                ),
                ...metricRows(report.totals),
                for (final source in report.sources.entries)
                  Text(
                    'Fuente de ${statusLabel(source.key)} · ${statusLabel(source.value)}',
                  ),
              ],
            ),
            Panel(
              'Datos de demostración',
              children: metricRows(report.demoTotals),
            ),
            for (final mechanism in report.mechanisms.items)
              Panel(
                mechanism.label,
                children: [
                  Text(statusLabel(mechanism.kind)),
                  Text(statusLabel(mechanism.status)),
                  Text(statusLabel(mechanism.availability)),
                  if (mechanism.demonstration) const Text('Demostración'),
                  if (mechanism.url != null) SelectableText(mechanism.url!),
                  if (mechanism.code != null) SelectableText(mechanism.code!),
                  ...metricRows(mechanism.counts),
                  if (mechanism.available) ...[
                    if (PerformanceInputs.tracking(mechanism.url) != null ||
                        mechanism.code != null)
                      ActionButton(
                        nativeSharing ? 'Compartir' : 'Copiar',
                        busy
                            ? null
                            : () => run(
                                () => sharePerformance(
                                  PerformanceInputs.tracking(mechanism.url)
                                          ?.toString() ??
                                      mechanism.code!,
                                ),
                              ),
                        secondary: true,
                      ),
                    if (PerformanceInputs.tracking(mechanism.url) != null)
                      ActionButton(
                        'Abrir enlace público',
                        busy
                            ? null
                            : () => run(() => openTrackingLink(mechanism.url!)),
                        secondary: true,
                      ),
                  ],
                  if (widget.workspace.brand &&
                      writable &&
                      mechanism.availability != 'COLLABORATION_CANCELLED')
                    ActionButton(
                      mechanism.status == 'ACTIVE' ? 'Desactivar' : 'Activar',
                      () => editOperation(
                        context,
                        OperationForm(
                          'Cambiar estado',
                          const {},
                          (_, request) async {
                            await widget.workspace.write(
                              widget.collaboration,
                              request,
                              () async {
                                await widget.workspace.repository
                                    .changeMechanism(
                                      mechanism,
                                      mechanism.status != 'ACTIVE',
                                      request,
                                    );
                              },
                              asBrand: true,
                            );
                          },
                          drafts: widget.workspace.drafts,
                          operationKey:
                              '${widget.collaboration}/status/${mechanism.id}',
                        ),
                        reload,
                      ),
                      secondary: true,
                    ),
                  if (widget.workspace.brand && writable && mechanism.available)
                    ActionButton(
                      'Registrar interacción',
                      () => editOperation(
                        context,
                        InteractionForm(
                          widget.workspace,
                          widget.collaboration,
                          mechanism,
                        ),
                        reload,
                      ),
                      secondary: true,
                    ),
                  ActionButton(
                    'Ver interacciones',
                    () => openPage(
                      context,
                      RemoteList<AttributionInteraction>(
                        'Interacciones',
                        (page) => widget.workspace.repository.interactions(
                          mechanism.id,
                          page,
                          start: report.start,
                          end: report.end,
                        ),
                        (context, event) => Panel(
                          statusLabel(event.type),
                          children: [
                            Text('Ocurrió ${displayDate(event.time)}'),
                            if (event.recordedAt != null)
                              Text(
                                'Registrada ${displayDate(event.recordedAt)}',
                              ),
                            Text('Fuente · ${statusLabel(event.source)}'),
                            Text(
                              event.included
                                  ? 'Incluida en totales'
                                  : 'Excluida de totales',
                            ),
                            if (event.demonstration) const Text('Demostración'),
                            if (event.evidenceStatus != null)
                              Text(
                                'Evidencia · ${statusLabel(event.evidenceStatus!)}',
                              ),
                            if (event.evidenceId != null)
                              ActionButton(
                                'Ver evidencia',
                                () => openPage(
                                  context,
                                  EvidenceScreen(
                                    widget.workspace,
                                    widget.collaboration,
                                    event.evidenceId!,
                                  ),
                                ),
                                secondary: true,
                              ),
                          ],
                        ),
                        actions: [
                          Text(
                            '${displayDate(report.start)} — ${displayDate(report.end)} · fin exclusivo',
                          ),
                        ],
                      ),
                    ),
                    secondary: true,
                  ),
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
                  onPressed: report.mechanisms.hasNext
                      ? () {
                          page++;
                          reload();
                        }
                      : null,
                  child: const Text('Siguiente'),
                ),
              ],
            ),
            if (widget.workspace.brand && writable)
              ActionButton(
                'Crear enlace o código',
                () => editOperation(
                  context,
                  CreateMechanismScreen(widget.workspace, widget.collaboration),
                  reload,
                ),
              ),
          ];
        },
        retry: reload,
        load: load,
        autoRefresh: !busy,
      ),
    ],
  );
}

class CreateMechanismScreen extends StatefulWidget {
  const CreateMechanismScreen(this.workspace, this.collaboration, {super.key});
  final PerformanceWorkspace workspace;
  final String collaboration;
  @override
  State<CreateMechanismScreen> createState() => _CreateMechanismScreenState();
}

class _CreateMechanismScreenState extends State<CreateMechanismScreen> {
  late Future<List<AttributionDestination>> destinations = widget
      .workspace
      .repository
      .destinations();
  OperationForm form(String kind, AttributionDestination? destination) =>
      OperationForm(
        kind == 'LINK' ? 'Crear enlace' : 'Crear código',
        const {'label': 'Nombre'},
        (fields, request) async {
          if (fields['label']!.isEmpty || fields['label']!.length > 120) {
            throw const Failure('Escribe un nombre de hasta 120 caracteres.');
          }
          await widget.workspace.write(widget.collaboration, request, () async {
            await widget.workspace.repository.createMechanism(
              widget.collaboration,
              kind,
              fields['label']!,
              destination?.id,
              request,
            );
          }, asBrand: true);
        },
        drafts: widget.workspace.drafts,
        operationKey:
            '${widget.collaboration}/create/$kind/${destination?.id ?? ''}',
      );
  @override
  Widget build(BuildContext context) => PerformanceAccess(
    widget.workspace,
    widget.collaboration,
    (writable) => Screen(
      'Enlaces y códigos',
      children: [
        if (!writable || !widget.workspace.brand)
          const Notice('Solo consulta.')
        else ...[
          ActionButton(
            'Crear código',
            () => openPage(context, form('CODE', null)),
          ),
          AsyncContent(
            destinations,
            (items) => [
              if (items.isEmpty)
                const Notice(
                  'No hay destinos autorizados para enlaces. Puedes crear un código.',
                ),
              for (final destination in items)
                Panel(
                  'Destino autorizado',
                  children: [
                    SelectableText(destination.url),
                    ActionButton(
                      'Crear enlace',
                      () => openPage(context, form('LINK', destination)),
                    ),
                  ],
                ),
            ],
            retry: () => setState(() {
              destinations = widget.workspace.repository.destinations();
            }),
          ),
        ],
      ],
    ),
  );
}
