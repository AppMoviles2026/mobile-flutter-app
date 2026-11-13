import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/preview_screen.dart';
import '../../../core/presentation/ui.dart';
import '../domain/performance.dart';

class ResultsPreview extends StatefulWidget {
  const ResultsPreview(this.repository, {super.key});
  final ResultRepository repository;

  @override
  State<ResultsPreview> createState() => _ResultsPreviewState();
}

class _ResultsPreviewState extends State<ResultsPreview> {
  bool empty = false;

  @override
  Widget build(BuildContext context) => PreviewScreen(
    'Resultados',
    children: [
      if (empty)
        const Notice('No hay métricas autorizadas para este periodo.')
      else
        for (final metric in widget.repository.metrics())
          Panel(
            metric.name,
            children: [
              Text(metric.value),
              Text('${metric.source} • ${metric.period}'),
            ],
          ),
      ActionButton(
        empty ? 'Mostrar métricas de ejemplo' : 'Ver sin métricas',
        () => setState(() => empty = !empty),
        secondary: true,
      ),
      const Panel(
        'Evidencia manual',
        children: [
          Text(
            'Captura de estadísticas presentada por el creador · pendiente de revisión',
          ),
        ],
      ),
      const Panel(
        'Atribución',
        children: [Text('Código de ejemplo MAKI10 · clics y usos declarados')],
      ),
    ],
  );
}

class HistoryPreview extends StatefulWidget {
  const HistoryPreview(this.repository, {super.key});
  final ResultRepository repository;

  @override
  State<HistoryPreview> createState() => _HistoryPreviewState();
}

class _HistoryPreviewState extends State<HistoryPreview> {
  bool empty = false;

  @override
  Widget build(BuildContext context) => PreviewScreen(
    'Historial',
    children: [
      if (empty)
        const Notice('Todavía no hay colaboraciones en el historial.')
      else
        Panel(
          'Sabores que conectan',
          children: const [Text('Maki House × Camila Rojas • Finalizada')],
          onTap: () => openPage(
            context,
            PreviewScreen(
              'Detalle del historial',
              children: [
                const Panel(
                  'Sabores que conectan',
                  children: [
                    Text('Entrega aprobada'),
                    Text('Compensación confirmada'),
                  ],
                ),
                ActionButton(
                  'Ver resultados',
                  () => openPage(context, ResultsPreview(widget.repository)),
                ),
              ],
            ),
          ),
        ),
      ActionButton(
        empty ? 'Mostrar historial de ejemplo' : 'Ver estado vacío',
        () => setState(() => empty = !empty),
        secondary: true,
      ),
    ],
  );
}
