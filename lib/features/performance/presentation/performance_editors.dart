import 'package:material_ui/material_ui.dart';

import '../../../core/domain/failure.dart';
import '../../../core/presentation/ui.dart';
import '../../../core/presentation/workspace_ui.dart';
import '../../collaboration/domain/workspace.dart' show ContentReference;
import '../application/performance_inputs.dart';
import '../application/performance_workspace.dart';
import '../domain/reports.dart';

class MetricsEditor extends StatefulWidget {
  const MetricsEditor(this.workspace, this.collaboration, {super.key});
  final PerformanceWorkspace workspace;
  final String collaboration;
  @override
  State<MetricsEditor> createState() => _MetricsEditorState();
}

class _MetricsEditorState extends State<MetricsEditor> {
  late Future<PerformanceSources> sources = load();
  Future<PerformanceSources> load() =>
      widget.workspace.sources(widget.collaboration, automatic: true);
  @override
  Widget build(BuildContext context) => Screen(
    'Consultar métricas de TikTok',
    children: [
      const Notice(
        'Selecciona una cuenta autorizada y la versión vigente de una entrega con enlace directo al video. TikTok requiere permiso de lectura de videos.',
      ),
      AsyncContent(
        sources,
        (data) {
          final submissions = data.submissions
              .where((s) => s.postId != null)
              .toList();
          if (data.socials.isEmpty || submissions.isEmpty) {
            return [
              Notice(
                data.socials.isEmpty
                    ? 'No hay cuentas TikTok autorizadas visibles.'
                    : 'No hay entregas vigentes con enlace directo a TikTok.',
              ),
            ];
          }
          return [
            ActionButton(
              'Preparar consulta',
              () => openPage(
                context,
                OperationForm(
                  'Consultar métricas',
                  const {
                    'social': 'Cuenta TikTok',
                    'submission': 'Entrega vigente',
                  },
                  (fields, request) async {
                    final social = data.socials
                        .where((s) => s.id == fields['social'])
                        .firstOrNull;
                    final submission = submissions
                        .where((s) => s.id == fields['submission'])
                        .firstOrNull;
                    if (social == null || submission == null) {
                      throw const Failure(
                        'Selecciona una cuenta y una entrega disponibles.',
                      );
                    }
                    await widget.workspace.write(
                      widget.collaboration,
                      request,
                      () async {
                        await widget.workspace.repository.refresh(
                          widget.collaboration,
                          social.id,
                          submission.id,
                          submission.postId!,
                          request,
                        );
                      },
                    );
                  },
                  drafts: widget.workspace.drafts,
                  operationKey: '${widget.collaboration}/metrics',
                  initial: {
                    'social': data.socials.length == 1
                        ? data.socials.single.id
                        : '',
                    'submission': submissions.length == 1
                        ? submissions.single.id
                        : '',
                  },
                  choices: {
                    'social': {
                      for (final s in data.socials) s.id: '@${s.username}',
                    },
                    'submission': {for (final s in submissions) s.id: s.label},
                  },
                ),
              ),
            ),
          ];
        },
        retry: () => setState(() {
          sources = load();
        }),
      ),
      ActionButton(
        'Actualizar cuentas y entregas',
        () => setState(() {
          sources = load();
        }),
        secondary: true,
      ),
    ],
  );
}

class EvidenceEditor extends StatefulWidget {
  const EvidenceEditor(this.workspace, this.collaboration, {super.key});
  final PerformanceWorkspace workspace;
  final String collaboration;
  @override
  State<EvidenceEditor> createState() => _EvidenceEditorState();
}

class _EvidenceEditorState extends State<EvidenceEditor> {
  late Future<PerformanceSources> sources = widget.workspace.sources(
    widget.collaboration,
    automatic: false,
  );
  @override
  Widget build(BuildContext context) => Screen(
    'Registrar evidencia',
    children: [
      AsyncContent(
        sources,
        (data) => [
          ActionButton(
            'Completar evidencia',
            () => openPage(
              context,
              OperationForm(
                'Registrar evidencia',
                const {
                  'submission': 'Versión de entrega (opcional)',
                  'description': 'Descripción',
                  'evidence': 'Enlaces HTTPS (uno por línea)',
                  'metrics':
                      'Métricas opcionales (nombre=valor, una por línea)',
                  'observed': 'Observada (AAAA-MM-DD HH:mm)',
                  'start': 'Inicio del periodo (AAAA-MM-DD HH:mm)',
                  'end': 'Fin del periodo (AAAA-MM-DD HH:mm)',
                },
                (fields, request) async {
                  final observed = inputDate(fields['observed']!),
                      start = inputDate(fields['start']!),
                      end = inputDate(fields['end']!);
                  PerformanceInputs.period(start, end, latest: observed);
                  if (observed.isAfter(DateTime.now())) {
                    throw const Failure(
                      'La fecha observada no puede ser futura.',
                    );
                  }
                  final description = fields['description']!;
                  if (description.isEmpty || description.length > 4000) {
                    throw const Failure(
                      'Completa una descripción de hasta 4000 caracteres.',
                    );
                  }
                  final submission = fields['submission']!;
                  if (submission.isNotEmpty &&
                      !data.submissions.any((s) => s.id == submission)) {
                    throw const Failure('Selecciona una entrega disponible.');
                  }
                  final refs = [
                    for (final line
                        in fields['evidence']!
                            .split('\n')
                            .where((s) => s.trim().isNotEmpty))
                      ContentReference(url: line.trim()),
                    for (final id
                        in fields['_assets']!
                            .split(',')
                            .where((s) => s.isNotEmpty))
                      ContentReference(assetId: id),
                  ];
                  PerformanceInputs.references(refs);
                  final metrics = PerformanceInputs.metrics(fields['metrics']!);
                  await widget.workspace.write(
                    widget.collaboration,
                    request,
                    () async {
                      await widget.workspace.repository.registerEvidence(
                        widget.collaboration,
                        submission.isEmpty ? null : submission,
                        description,
                        refs,
                        metrics,
                        observed,
                        start,
                        end,
                        request,
                      );
                    },
                    asBrand: false,
                  );
                },
                initial: const {'submission': ''},
                choices: {
                  'submission': {
                    '': 'Sin asociar',
                    for (final s in data.submissions) s.id: s.label,
                  },
                },
                assetRepository: widget.workspace.assets,
                assetPath:
                    'collaborations/${widget.collaboration}/evidence-assets',
                drafts: widget.workspace.drafts,
                operationKey: '${widget.collaboration}/evidence',
              ),
            ),
          ),
        ],
        retry: () => setState(() {
          sources = widget.workspace.sources(
            widget.collaboration,
            automatic: false,
          );
        }),
      ),
    ],
  );
}

class InteractionForm extends StatefulWidget {
  const InteractionForm(
    this.workspace,
    this.collaboration,
    this.mechanism, {
    super.key,
  });
  final PerformanceWorkspace workspace;
  final String collaboration;
  final AttributionMechanism mechanism;
  @override
  State<InteractionForm> createState() => _InteractionFormState();
}

class _InteractionFormState extends State<InteractionForm> {
  late Future<List<PerformanceEvidence>> evidence = load();
  Future<List<PerformanceEvidence>> load() => widget.workspace
      .supportingEvidence(widget.collaboration, widget.mechanism);
  @override
  Widget build(BuildContext context) => Screen(
    'Registrar interacción',
    children: [
      AsyncContent(
        evidence,
        (data) {
          if (data.isEmpty) {
            return [
              const Notice(
                'No hay evidencia elegible para respaldar esta interacción.',
              ),
            ];
          }
          if (!widget.mechanism.available) {
            return [
              const Notice(
                'El mecanismo no está disponible para registrar interacciones.',
              ),
            ];
          }
          return [
            ActionButton(
              'Completar declaración',
              () => openPage(
                context,
                OperationForm(
                  'Registrar interacción',
                  const {
                    'type': 'Tipo de interacción',
                    'time': 'Cuándo ocurrió (AAAA-MM-DD HH:mm)',
                    'evidence': 'Evidencia de respaldo',
                  },
                  (fields, request) async {
                    final time = inputDate(fields['time']!),
                        created = widget.mechanism.createdAt;
                    final type = fields['type']!,
                        evidence = fields['evidence']!;
                    if (created == null ||
                        time.isBefore(created) ||
                        time.isAfter(DateTime.now())) {
                      throw const Failure(
                        'La fecha debe estar entre la creación del mecanismo y ahora.',
                      );
                    }
                    if (!data.any((e) => e.id == evidence) ||
                        ![
                          'INQUIRY',
                          if (widget.mechanism.kind == 'CODE')
                            'CODE_REDEMPTION',
                        ].contains(type)) {
                      throw const Failure(
                        'Selecciona un tipo y una evidencia disponibles.',
                      );
                    }
                    await widget.workspace.write(
                      widget.collaboration,
                      request,
                      () async {
                        await widget.workspace.repository.recordInteraction(
                          widget.mechanism,
                          type,
                          time,
                          evidence,
                          request,
                        );
                      },
                      asBrand: true,
                    );
                  },
                  initial: const {'type': 'INQUIRY'},
                  choices: {
                    'type': {
                      'INQUIRY': 'Consulta',
                      if (widget.mechanism.kind == 'CODE')
                        'CODE_REDEMPTION': 'Canje de código',
                    },
                    'evidence': {
                      for (final e in data)
                        e.id: '${e.description} · ${statusLabel(e.status)}',
                    },
                  },
                  drafts: widget.workspace.drafts,
                  operationKey:
                      '${widget.collaboration}/interaction/${widget.mechanism.id}',
                ),
              ),
            ),
          ];
        },
        retry: () => setState(() {
          evidence = load();
        }),
      ),
    ],
  );
}
