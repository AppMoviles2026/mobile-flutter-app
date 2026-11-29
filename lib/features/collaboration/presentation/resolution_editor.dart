import 'package:material_ui/material_ui.dart';

import '../../../core/domain/failure.dart';
import '../../../core/presentation/ui.dart';
import '../../../core/presentation/workspace_ui.dart';
import '../domain/workspace.dart';
import 'workspace_screen.dart';

class ResolutionEditor extends StatefulWidget {
  const ResolutionEditor(this.workspace, this.incident, {super.key});
  final CollaborationWorkspace workspace;
  final IncidentRecord incident;
  @override
  State<ResolutionEditor> createState() => _ResolutionEditorState();
}

class _ResolutionEditorState extends State<ResolutionEditor> {
  late Future<List<DeliveryRecord>> deliveries = load();
  Future<List<DeliveryRecord>> load() async {
    final result = <DeliveryRecord>[];
    for (var page = 0; ; page++) {
      final data = await widget.workspace.repository.deliveries(
        widget.incident.collaborationId,
        page,
      );
      result.addAll(
        data.items.where((delivery) => delivery.status == 'REJECTED'),
      );
      if (!data.hasNext) break;
    }
    return result;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<DeliveryRecord>>(
    future: deliveries,
    builder: (context, state) {
      if (state.connectionState != ConnectionState.done) {
        return const Screen(
          'Proponer resolución',
          children: [LinearProgressIndicator()],
        );
      }
      if (state.hasError) {
        return Screen(
          'Proponer resolución',
          children: [
            Notice(
              errorText(state.error!),
              error: true,
              retry: () => setState(() => deliveries = load()),
            ),
          ],
        );
      }
      final pieces = state.data!;
      return OperationForm(
        'Proponer resolución',
        const {
          'outcome': 'Resultado',
          'description': 'Descripción',
          'delivery': 'Entrega para ampliar corrección (opcional)',
          'deadline': 'Nuevo plazo de corrección (opcional)',
        },
        (fields, request) async {
          final outcome = fields['outcome']!;
          final description = fields['description']!;
          if (description.isEmpty || description.length > 4000) {
            throw const Failure('Completa la descripción de la resolución.');
          }
          DeliveryRecord? delivery;
          DateTime? deadline;
          if (outcome == 'EXTEND_CORRECTION') {
            delivery = pieces
                .where((piece) => piece.id == fields['delivery'])
                .firstOrNull;
            deadline = inputDate(fields['deadline']!);
            if (delivery == null || !deadline.isAfter(DateTime.now())) {
              throw const Failure('Selecciona la entrega y un plazo futuro.');
            }
          }
          await widget.workspace.repository.proposeResolution(
            widget.incident,
            outcome,
            description,
            request,
            delivery: delivery,
            deadline: deadline,
          );
        },
        choices: {
          'delivery': {
            for (final piece in pieces)
              piece.id:
                  'Pieza ${piece.revision} · ${displayDate(piece.submittedAt)}',
          },
        },
      );
    },
  );
}
