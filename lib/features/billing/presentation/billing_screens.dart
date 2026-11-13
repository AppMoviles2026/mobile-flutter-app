import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/preview_screen.dart';
import '../../../core/presentation/ui.dart';
import '../domain/billing.dart';

class BillingPreview extends StatelessWidget {
  const BillingPreview(this.repository, {super.key});
  final BillingPreviewRepository repository;

  @override
  Widget build(BuildContext context) => PreviewScreen(
    'Facturación',
    children: [
      Panel(
        'Medios de pago',
        onTap: () => openPage(context, const PaymentPreview()),
        children: const [Text('Consulta el estado de la vinculación.')],
      ),
      for (final plan in repository.plans())
        Panel(
          plan.name,
          children: [
            Text(plan.description),
            const Text('Precio por definir'),
            ActionButton(
              'Elegir ${plan.name}',
              () => openPage(
                context,
                PreviewStates(
                  'Suscripción',
                  'Pendiente',
                  const {
                    'Simular suscripción activa': 'Activa',
                    'Ver cobro fallido': 'Cobro fallido · plan sin activar',
                    'Ver operación sin medio':
                        'Agrega un medio de pago para continuar',
                  },
                  details: [
                    Panel(plan.name, children: const []),
                    ActionButton(
                      'Gestionar medio de pago',
                      () => openPage(context, const PaymentPreview()),
                      secondary: true,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
    ],
  );
}

class PaymentPreview extends StatelessWidget {
  const PaymentPreview({super.key});

  @override
  Widget build(BuildContext context) =>
      const PreviewStates('Medios de pago', 'Sin medio de pago', {
        'Ver vinculación correcta': 'Medio de demostración vinculado',
        'Ver validación fallida': 'No se pudo validar el medio de pago',
        'Ver estado sin medio': 'Sin medio de pago',
      });
}

class CompensationPreview extends StatelessWidget {
  const CompensationPreview(this.repository, {super.key, this.onIncidents});
  final BillingPreviewRepository repository;
  final VoidCallback? onIncidents;

  @override
  Widget build(BuildContext context) => PreviewStates(
    'Compensación',
    CompensationState.pending.label,
    {
      for (final state in CompensationState.values)
        'Ver estado: ${state.label.toLowerCase()}': state.label,
    },
    details: [
      Panel(repository.compensation(), children: const [Text('Canje + pago')]),
      if (onIncidents != null)
        ActionButton('Ir a incidencias', onIncidents, secondary: true),
    ],
  );
}
