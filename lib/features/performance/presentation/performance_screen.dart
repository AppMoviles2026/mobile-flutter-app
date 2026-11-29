import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/ui.dart';
import '../../../core/domain/failure.dart';
import '../../../core/domain/private_asset.dart';
import '../../../core/presentation/asset_picker.dart';
import '../../../core/presentation/workspace_ui.dart';

import '../../collaboration/domain/workspace.dart' show ContentReference;
import '../application/performance_inputs.dart';
import '../domain/reports.dart';

List<Widget> metricRows(Map<String, int> metrics) => [
  for (final entry in metrics.entries)
    Text(
      '${const {'reach': 'Alcance', 'impressions': 'Impresiones', 'views': 'Visualizaciones', 'likes': 'Me gusta', 'comments': 'Comentarios', 'shares': 'Compartidos', 'clicks': 'Clics', 'inquiries': 'Consultas', 'codeRedemptions': 'Canjes de código'}[entry.key.toLowerCase()] ?? entry.key} · ${entry.value}',
    ),
];

class PerformanceScreen extends StatefulWidget {
  const PerformanceScreen(
    this.repository,
    this.collaboration,
    this.brand, {
    super.key,
    this.assets,
  });
  final PerformanceRepository repository;
  final PrivateAssetRepository? assets;
  final String collaboration;
  final bool brand;
  @override
  State<PerformanceScreen> createState() => _PerformanceScreenState();
}

class _PerformanceScreenState extends State<PerformanceScreen> {
  int page = 0;
  late Future<MetricsReport> report = widget.repository.metrics(
    widget.collaboration,
    page,
  );
  void reload() => setState(
    () => report = widget.repository.metrics(widget.collaboration, page),
  );
  @override
  Widget build(BuildContext context) => Screen(
    'Resultados',
    children: [
      AsyncContent(
        report,
        (value) => [
          Panel(
            'Métricas automáticas',
            children: [
              Text(statusLabel(value.availability)),
              Text('${value.evidenceCount} evidencias manuales'),
            ],
          ),
          for (final publication in value.publications.items)
            Panel(
              publication.platform,
              children: [
                Text(statusLabel(publication.availability)),
                if (publication.snapshot case final snapshot?) ...[
                  Text(
                    '${snapshot.provider} · ${statusLabel(snapshot.source)}',
                  ),
                  Text(
                    '${displayDate(snapshot.start)} — ${displayDate(snapshot.end)}',
                  ),
                  Text('Capturada ${displayDate(snapshot.capturedAt)}'),
                  ...metricRows(snapshot.metrics),
                ],
                for (final submission in publication.submissions)
                  ActionButton(
                    'Actualizar estadísticas',
                    () => editOperation(
                      context,
                      OperationForm('Actualizar estadísticas', const {}, (
                        _,
                        request,
                      ) async {
                        await widget.repository.refresh(
                          widget.collaboration,
                          publication.socialId,
                          submission,
                          publication.postId,
                          request,
                        );
                      }),
                      reload,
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
        ],
        retry: reload,
      ),
      ActionButton(
        'Evidencia manual',
        () => openPage(
          context,
          EvidenceList(
            widget.repository,
            widget.collaboration,
            widget.brand,
            assets: widget.assets,
          ),
        ),
        secondary: true,
      ),
      ActionButton(
        'Atribución',
        () => openPage(
          context,
          AttributionScreen(
            widget.repository,
            widget.collaboration,
            widget.brand,
          ),
        ),
        secondary: true,
      ),
      ActionButton(
        'Historial de métricas',
        () => openPage(
          context,
          RemoteList<MetricsSnapshot>(
            'Capturas',
            (page) => widget.repository.snapshots(widget.collaboration, page),
            (context, snapshot) => Panel(
              snapshot.provider,
              children: [
                Text(statusLabel(snapshot.source)),
                Text(displayDate(snapshot.capturedAt)),
                Text(
                  '${displayDate(snapshot.start)} — ${displayDate(snapshot.end)}',
                ),
                ...metricRows(snapshot.metrics),
              ],
            ),
          ),
        ),
        secondary: true,
      ),
      ActionButton('Actualizar', reload, secondary: true),
    ],
  );
}

class EvidenceList extends StatelessWidget {
  const EvidenceList(
    this.repository,
    this.collaboration,
    this.brand, {
    super.key,
    this.assets,
  });
  final PerformanceRepository repository;
  final PrivateAssetRepository? assets;
  final String collaboration;
  final bool brand;
  @override
  Widget build(BuildContext context) => RemoteList<PerformanceEvidence>(
    'Evidencia manual',
    (page) => repository.evidence(collaboration, page),
    (context, evidence) => Panel(
      evidence.description,
      children: [
        Text(statusLabel(evidence.status)),
        if (evidence.demonstration) const Text('Demostración'),
      ],
      onTap: () => openPage(
        context,
        EvidenceScreen(repository, evidence.id, brand, assets: assets),
      ),
    ),
    actions: [
      if (!brand)
        ActionButton(
          'Registrar evidencia',
          () => openPage(
            context,
            OperationForm(
              'Registrar evidencia',
              const {
                'submission': 'ID de la entrega (opcional)',
                'description': 'Descripción',
                'reference': 'Enlace HTTPS de evidencia',
                'metrics': 'Métricas (una por línea, nombre=valor)',
                'observed': 'Fecha observada (AAAA-MM-DD HH:mm)',
                'start': 'Inicio del periodo',
                'end': 'Fin del periodo',
              },
              (fields, request) async {
                final start = inputDate(fields['start']!);
                final end = inputDate(fields['end']!);
                PerformanceInputs.period(
                  start,
                  end,
                  latest: inputDate(fields['observed']!),
                );
                final references = [
                  if (fields['reference']!.isNotEmpty)
                    ContentReference(url: fields['reference']),
                  for (final id
                      in fields['_assets']!
                          .split(',')
                          .where((id) => id.isNotEmpty))
                    ContentReference(assetId: id),
                ];
                for (final reference in references.where(
                  (reference) => reference.url != null,
                )) {
                  final uri = Uri.tryParse(reference.url!);
                  if (uri == null ||
                      uri.scheme != 'https' ||
                      uri.host.isEmpty ||
                      uri.userInfo.isNotEmpty) {
                    throw const Failure('Ingresa un enlace HTTPS válido.');
                  }
                }
                if (references.isEmpty) {
                  throw const Failure(
                    'Agrega un enlace o un archivo de evidencia.',
                  );
                }
                await repository.registerEvidence(
                  collaboration,
                  fields['submission']!.isEmpty ? null : fields['submission'],
                  fields['description']!,
                  references,
                  PerformanceInputs.metrics(fields['metrics']!),
                  inputDate(fields['observed']!),
                  start,
                  end,
                  request,
                );
              },
              assetRepository: assets,
              assetPath: 'collaborations/$collaboration/evidence-assets',
            ),
          ),
        ),
    ],
  );
}

class EvidenceScreen extends StatefulWidget {
  const EvidenceScreen(
    this.repository,
    this.id,
    this.brand, {
    super.key,
    this.assets,
  });
  final PrivateAssetRepository? assets;
  final PerformanceRepository repository;
  final String id;
  final bool brand;
  @override
  State<EvidenceScreen> createState() => _EvidenceScreenState();
}

class _EvidenceScreenState extends State<EvidenceScreen> {
  late Future<PerformanceEvidence> value = widget.repository.evidenceDetail(
    widget.id,
  );
  void reload() =>
      setState(() => value = widget.repository.evidenceDetail(widget.id));
  @override
  Widget build(BuildContext context) => Screen(
    'Detalle de evidencia',
    children: [
      AsyncContent(
        value,
        (evidence) => [
          Panel(
            evidence.description,
            children: [
              Text(statusLabel(evidence.status)),
              if (evidence.demonstration) const Text('Demostración'),
              Text('Observada ${displayDate(evidence.observedAt)}'),
              Text(
                '${displayDate(evidence.start)} — ${displayDate(evidence.end)}',
              ),
              ...metricRows(evidence.metrics),
              for (final reference in evidence.references)
                if (reference.url != null)
                  SelectableText(reference.url!)
                else if (widget.assets != null && reference.assetId != null)
                  ActionButton('Guardar archivo adjunto', () async {
                    try {
                      await savePrivateAsset(
                        widget.assets!,
                        'performance-assets',
                        reference.assetId!,
                      );
                      if (context.mounted) notify(context, 'Archivo guardado.');
                    } on Object catch (error) {
                      if (context.mounted) notify(context, errorText(error));
                    }
                  }, secondary: true),
              if (evidence.observations != null) Text(evidence.observations!),
            ],
          ),
          if (widget.brand && evidence.status == 'UNVERIFIED')
            for (final verified in [true, false])
              ActionButton(
                verified ? 'Verificar evidencia' : 'Rechazar evidencia',
                () => editOperation(
                  context,
                  OperationForm(
                    verified ? 'Verificar evidencia' : 'Rechazar evidencia',
                    const {'observations': 'Observaciones'},
                    (fields, request) async {
                      await widget.repository.reviewEvidence(
                        evidence,
                        verified,
                        fields['observations']!,
                        request,
                      );
                    },
                  ),
                  reload,
                ),
                secondary: !verified,
              ),
          ActionButton('Actualizar', reload, secondary: true),
        ],
        retry: reload,
      ),
    ],
  );
}

class AttributionScreen extends StatefulWidget {
  const AttributionScreen(
    this.repository,
    this.collaboration,
    this.brand, {
    super.key,
  });
  final PerformanceRepository repository;
  final String collaboration;
  final bool brand;
  @override
  State<AttributionScreen> createState() => _AttributionScreenState();
}

class _AttributionScreenState extends State<AttributionScreen> {
  final start = TextEditingController(), end = TextEditingController();
  DateTime? from, to;
  String? error;
  int page = 0;
  late Future<AttributionReport> value = widget.repository.attribution(
    widget.collaboration,
    page,
  );
  void reload() => setState(
    () => value = widget.repository.attribution(
      widget.collaboration,
      page,
      start: from,
      end: to,
    ),
  );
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
      Entry('Inicio del periodo (opcional)', start),
      Entry('Fin del periodo (opcional)', end),
      if (error != null) Notice(error!, error: true),
      ActionButton('Aplicar periodo', () {
        try {
          from = start.text.trim().isEmpty ? null : inputDate(start.text);
          to = end.text.trim().isEmpty ? null : inputDate(end.text);
          if (from != null && to != null) PerformanceInputs.period(from!, to!);
          error = null;
          page = 0;
          reload();
        } on Object catch (failure) {
          setState(() => error = errorText(failure));
        }
      }, secondary: true),
      AsyncContent(
        value,
        (report) => [
          Panel(
            'Resultados estimados',
            children: [
              Text(report.warning),
              Text('${displayDate(report.start)} — ${displayDate(report.end)}'),
              ...metricRows(report.totals),
            ],
          ),
          if (report.demoTotals.values.any((value) => value > 0))
            Panel(
              'Datos de demostración',
              children: metricRows(report.demoTotals),
            ),
          for (final mechanism in report.mechanisms.items)
            Panel(
              mechanism.label,
              children: [
                Text(statusLabel(mechanism.status)),
                Text(statusLabel(mechanism.availability)),
                if (mechanism.demonstration) const Text('Demostración'),
                if (mechanism.url != null) SelectableText(mechanism.url!),
                if (mechanism.code != null) SelectableText(mechanism.code!),
                ...metricRows(mechanism.counts),
                if (widget.brand) ...[
                  ActionButton(
                    mechanism.status == 'ACTIVE' ? 'Desactivar' : 'Activar',
                    () => editOperation(
                      context,
                      OperationForm('Cambiar estado', const {}, (
                        _,
                        request,
                      ) async {
                        await widget.repository.changeMechanism(
                          mechanism,
                          mechanism.status != 'ACTIVE',
                          request,
                        );
                      }),
                      reload,
                    ),
                    secondary: true,
                  ),
                  ActionButton(
                    'Registrar interacción',
                    () => editOperation(
                      context,
                      InteractionForm(
                        widget.repository,
                        widget.collaboration,
                        mechanism,
                      ),
                      reload,
                    ),
                    secondary: true,
                  ),
                ],
                ActionButton(
                  'Ver interacciones',
                  () => openPage(
                    context,
                    RemoteList<AttributionInteraction>(
                      'Interacciones',
                      (page) =>
                          widget.repository.interactions(mechanism.id, page),
                      (context, event) => Panel(
                        statusLabel(event.type),
                        children: [
                          Text(displayDate(event.time)),
                          Text(statusLabel(event.source)),
                          Text(
                            event.included
                                ? 'Incluida en totales'
                                : 'Pendiente de inclusión',
                          ),
                          if (event.demonstration) const Text('Demostración'),
                        ],
                      ),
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
        ],
        retry: reload,
      ),
      if (widget.brand)
        ActionButton(
          'Crear enlace o código',
          () => openPage(
            context,
            CreateMechanismScreen(
              widget.repository,
              widget.collaboration,
              reload,
            ),
          ),
        ),
      ActionButton('Actualizar', reload, secondary: true),
    ],
  );
}

class CreateMechanismScreen extends StatefulWidget {
  const CreateMechanismScreen(
    this.repository,
    this.collaboration,
    this.onSaved, {
    super.key,
  });
  final PerformanceRepository repository;
  final String collaboration;
  final VoidCallback onSaved;
  @override
  State<CreateMechanismScreen> createState() => _CreateMechanismScreenState();
}

class _CreateMechanismScreenState extends State<CreateMechanismScreen> {
  late Future<List<AttributionDestination>> destinations = widget.repository
      .destinations();
  @override
  Widget build(BuildContext context) => Screen(
    'Enlaces y códigos',
    children: [
      AsyncContent(
        destinations,
        (items) => [
          for (final destination in items)
            Panel(
              'Destino autorizado',
              children: [
                Text(destination.id),
                SelectableText(destination.url),
                ActionButton(
                  'Crear enlace',
                  () => editOperation(
                    context,
                    OperationForm(
                      'Crear enlace',
                      const {'label': 'Nombre del enlace'},
                      (fields, request) async {
                        await widget.repository.createMechanism(
                          widget.collaboration,
                          'LINK',
                          fields['label']!,
                          destination.id,
                          request,
                        );
                        widget.onSaved();
                      },
                    ),
                    () {},
                  ),
                ),
              ],
            ),
          ActionButton(
            'Crear código',
            () => editOperation(
              context,
              OperationForm(
                'Crear código',
                const {'label': 'Nombre del código'},
                (fields, request) async {
                  await widget.repository.createMechanism(
                    widget.collaboration,
                    'CODE',
                    fields['label']!,
                    null,
                    request,
                  );
                  widget.onSaved();
                },
              ),
              () {},
            ),
          ),
        ],
        retry: () =>
            setState(() => destinations = widget.repository.destinations()),
      ),
    ],
  );
}

class InteractionForm extends StatefulWidget {
  const InteractionForm(
    this.repository,
    this.collaboration,
    this.mechanism, {
    super.key,
  });
  final PerformanceRepository repository;
  final String collaboration;
  final AttributionMechanism mechanism;
  @override
  State<InteractionForm> createState() => _InteractionFormState();
}

class _InteractionFormState extends State<InteractionForm> {
  late Future<Map<String, String>> evidence = load();
  Future<Map<String, String>> load() async {
    final result = <String, String>{};
    for (var page = 0; ; page++) {
      final data = await widget.repository.evidence(
        widget.collaboration,
        page,
        status: 'VERIFIED',
      );
      for (final item in data.items) {
        result[item.id] = item.description;
      }
      if (!data.hasNext) break;
    }
    return result;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, String>>(
    future: evidence,
    builder: (context, state) {
      if (state.connectionState != ConnectionState.done) {
        return const Screen(
          'Registrar interacción',
          children: [LinearProgressIndicator()],
        );
      }
      if (state.hasError) {
        return Screen(
          'Registrar interacción',
          children: [
            Notice(
              errorText(state.error!),
              error: true,
              retry: () => setState(() => evidence = load()),
            ),
          ],
        );
      }
      if (state.data!.isEmpty) {
        return const Screen(
          'Registrar interacción',
          children: [
            Notice(
              'Primero revisa una evidencia manual para respaldar la interacción.',
            ),
          ],
        );
      }
      return OperationForm(
        'Registrar interacción',
        const {
          'type': 'Tipo de interacción',
          'time': 'Fecha de interacción',
          'evidence': 'Evidencia verificada',
        },
        (fields, request) async {
          final time = inputDate(fields['time']!);
          if (time.isAfter(DateTime.now()) ||
              !state.data!.containsKey(fields['evidence'])) {
            throw const Failure('Selecciona una evidencia y una fecha pasada.');
          }
          await widget.repository.recordInteraction(
            widget.mechanism,
            fields['type']!,
            time,
            fields['evidence']!,
            request,
          );
        },
        choices: {'evidence': state.data!},
      );
    },
  );
}
