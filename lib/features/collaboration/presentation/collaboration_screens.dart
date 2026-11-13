import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/preview_screen.dart';
import '../../../core/presentation/ui.dart';
import '../../billing/presentation/billing_screens.dart';
import '../../billing/domain/billing.dart';
import '../../performance/domain/performance.dart';
import '../../performance/presentation/result_screens.dart';
import '../domain/collaboration.dart';

class CollaborationsPreview extends StatelessWidget {
  const CollaborationsPreview(
    this.repository,
    this.billing,
    this.results,
    this.brand, {
    super.key,
  });
  final CollaborationRepository repository;
  final BillingPreviewRepository billing;
  final ResultRepository results;
  final bool brand;

  @override
  Widget build(BuildContext context) {
    final active = repository.active();
    return PreviewScreen(
      'Colaboraciones',
      embedded: true,
      children: [
        Panel(
          active.campaign,
          tint: true,
          onTap: () => openPage(context, detail(context, active)),
          children: [Text(active.parties), Text(active.state)],
        ),
        if (brand)
          ActionButton(
            'Evaluar postulantes',
            () => openPage(context, applicants(context, active)),
            secondary: true,
          ),
        ActionButton(
          'Ver acuerdo',
          () => openPage(context, agreement(context, active)),
          secondary: true,
        ),
        if (brand)
          ActionButton(
            'Facturación',
            () => openPage(context, BillingPreview(billing)),
            secondary: true,
          ),
        ActionButton(
          'Historial',
          () => openPage(context, HistoryPreview(results)),
          secondary: true,
        ),
      ],
    );
  }

  Widget applicants(
    BuildContext context,
    Collaboration active,
  ) => PreviewScreen(
    'Postulantes',
    children: [
      for (final name in ['Camila Rojas', 'Mateo León'])
        Panel(
          name,
          children: const [Text('Postulación pendiente')],
          onTap: () => openPage(
            context,
            PreviewStates(
              'Detalle de postulante',
              'Pendiente',
              const {'Seleccionar': 'Seleccionada', 'Rechazar': 'Rechazada'},
              details: [
                Panel(
                  name,
                  children: const [Text('Perfil y propuesta de demostración')],
                ),
                ActionButton(
                  'Revisar acuerdo',
                  () => openPage(context, agreement(context, active)),
                  secondary: true,
                ),
              ],
            ),
          ),
        ),
    ],
  );

  Widget agreement(BuildContext context, Collaboration active) => PreviewStates(
    'Acuerdo de colaboración',
    'Pendiente de aceptación',
    const {
      'Acepto las condiciones': 'Pendiente de confirmación de la otra parte',
      'Ver ambas partes confirmadas': 'Confirmado por ambas partes',
      'Rechazar condiciones': 'Rechazado',
    },
    details: [
      Panel(
        active.campaign,
        children: [
          Text(active.parties),
          Text('Entrega acordada · ${active.deadline}'),
        ],
      ),
      ActionButton(
        'Ver colaboración',
        () => openPage(context, detail(context, active)),
        secondary: true,
      ),
    ],
  );

  Widget detail(BuildContext context, Collaboration active) => PreviewScreen(
    'Detalle de colaboración',
    children: [
      Panel(
        active.campaign,
        tint: true,
        children: [
          Text(active.parties),
          Text(active.state),
          Text('Fecha acordada · ${active.deadline}'),
        ],
      ),
      if (brand)
        ActionButton(
          'Revisar entregable',
          () => openPage(
            context,
            const PreviewForm(
              'Revisar entregable',
              ['Observación'],
              'Solicitar corrección',
              'Rechazado · corrección solicitada',
              options: {
                'Aprobar entregable': 'Aprobado · compensación habilitada',
                'Ver nueva versión': 'Nueva versión pendiente de revisión',
              },
            ),
          ),
        )
      else
        ActionButton(
          'Entregar contenido y evidencia',
          () => openPage(
            context,
            const PreviewForm(
              'Entregar contenido y evidencia',
              ['Enlace del contenido', 'Evidencia'],
              'Presentar entrega',
              'Entrega registrada · pendiente de validación',
              options: {
                'Ver entrega fuera de plazo':
                    'Entrega recibida fuera del plazo acordado',
                'Presentar corrección': 'Nueva versión pendiente de validación',
              },
            ),
          ),
        ),
      ActionButton(
        'Ver compensación',
        () => openPage(
          context,
          CompensationPreview(
            billing,
            onIncidents: () => openPage(context, incidents(context)),
          ),
        ),
        secondary: true,
      ),
      ActionButton(
        'Incidencias',
        () => openPage(context, incidents(context)),
        secondary: true,
      ),
      if (brand)
        ActionButton(
          'Ver resultados',
          () => openPage(context, ResultsPreview(results)),
          secondary: true,
        ),
    ],
  );

  Widget incidents(BuildContext context) => PreviewStates(
    'Incidencias',
    'Sin incidencias abiertas',
    const {'Ver resolución registrada': 'Resuelta · acuerdo actualizado'},
    details: [
      ActionButton(
        'Registrar incidencia',
        () => openPage(
          context,
          const PreviewForm(
            'Registrar incidencia',
            ['Motivo', 'Descripción del problema'],
            'Registrar incidencia',
            'Incidencia registrada en el historial',
          ),
        ),
      ),
    ],
  );
}

class PreviewForm extends StatefulWidget {
  const PreviewForm(
    this.title,
    this.fields,
    this.action,
    this.success, {
    super.key,
    this.options = const {},
  });
  final String title, action, success;
  final List<String> fields;
  final Map<String, String> options;

  @override
  State<PreviewForm> createState() => _PreviewFormState();
}

class _PreviewFormState extends State<PreviewForm> {
  late final entries = List.generate(
    widget.fields.length,
    (_) => TextEditingController(),
  );
  String? status;
  bool invalid = false;

  @override
  void dispose() {
    for (final entry in entries) {
      entry.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PreviewScreen(
    widget.title,
    children: [
      for (var index = 0; index < entries.length; index++)
        Entry(
          widget.fields[index],
          entries[index],
          lines: index == entries.length - 1 ? 3 : 1,
        ),
      if (status != null) Notice(status!, error: invalid),
      ActionButton(
        widget.action,
        () => setState(() {
          invalid = entries.any((entry) => entry.text.trim().isEmpty);
          status = invalid
              ? 'Completa los campos solicitados.'
              : widget.success;
        }),
      ),
      for (final option in widget.options.entries)
        ActionButton(
          option.key,
          () => setState(() {
            invalid = false;
            status = option.value;
          }),
          secondary: true,
        ),
    ],
  );
}
