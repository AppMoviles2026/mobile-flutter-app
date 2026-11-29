import '../domain/private_asset.dart';
import 'asset_picker.dart';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../domain/failure.dart';
import 'ui.dart';

String statusLabel(String value) =>
    const {
      'UNVERIFIED': 'Sin revisar',
      'NO_DATA': 'Sin métricas automáticas',
      'AVAILABLE_STALE': 'Captura anterior disponible',
      'HISTORICAL_ONLY': 'Solo historial',
      'AUTHORIZATION_REQUIRED': 'Requiere autorizar la cuenta',
      'INSUFFICIENT_SCOPE': 'Falta el permiso de lectura de videos',
      'PROVIDER_NOT_CONFIGURED': 'El proveedor todavía no está configurado',
      'PROVIDER_UNAVAILABLE': 'El proveedor no está disponible',
      'UNSUPPORTED_PROVIDER': 'Red sin métricas automáticas',
      'RATE_LIMITED': 'Límite de consultas del proveedor',
      'AUTOMATED': 'Automática',
      'LIFETIME': 'Acumulada desde la publicación',
      'NO_MECHANISM': 'Sin enlaces ni códigos',
      'NO_INTERACTIONS': 'Sin interacciones en el periodo',
      'DESTINATION_UNAVAILABLE': 'Destino no disponible',
      'COLLABORATION_CANCELLED': 'Colaboración cancelada',
      'LINK': 'Enlace',
      'CODE': 'Código',
      'INQUIRY': 'Consulta',
      'CODE_REDEMPTION': 'Uso de código',
      'FIRST_PARTY_TRACKING': 'Registro del enlace CollabPro',
      'BRAND_DECLARATION': 'Declaración de empresa',
      'PREPARING': 'En preparación',
      'PENDING_APPROVAL': 'Pendiente de aprobación',
      'AWAITING_COMPANY_APPROVAL': 'Pendiente de aprobación de la empresa',
      'COMPLETING': 'Confirmando vinculación',
      'CANCEL_PENDING': 'Cancelación pendiente',
      'PAYMENT_PENDING': 'Pendiente de confirmación del cobro',
      'CAPTURE_PENDING': 'Pendiente de confirmación del cobro',
      'PENDING_DELIVERABLES': 'Pendiente de entregas aprobadas',
      'READY_FOR_PAYMENT': 'Lista para pago',
      'PAYOUT_PENDING': 'Envío pendiente',
      'BLOCKED_INCIDENT': 'Bloqueada por incidencia',
      'NON_MONETARY': 'Compensación no monetaria',
      'UNSUPPORTED_PAYMENT_CURRENCY':
          'PayPal Sandbox no admite la moneda del acuerdo',
      'METHOD_REQUIRED':
          'Vincula un medio activo de empresa y una cuenta receptora',
      'PROVIDER_ACCOUNT_MISMATCH':
          'La cuenta PayPal no coincide con la vinculada',
      'RECONCILIATION_REQUIRED': 'Pendiente de revisión con PayPal Sandbox',
      'ACTIVE': 'Activa',
      'PENDING': 'Pendiente',
      'ACCEPTED': 'Aceptado',
      'REJECTED': 'Rechazado',
      'COMPLETED': 'Finalizada',
      'CANCELLED': 'Cancelada',
      'EXPIRED': 'Vencida',
      'DISPUTED': 'En disputa',
      'UNDER_REVIEW': 'En revisión',
      'APPROVED': 'Aprobado',
      'SUBMITTED': 'Presentado',
      'OPEN': 'Abierta',
      'RESOLVED': 'Resuelta',
      'PROPOSED': 'Propuesta',
      'VERIFIED': 'Verificada',
      'INACTIVE': 'Inactivo',
      'NONE': 'Sin suscripción',
      'APPROVAL_PENDING': 'Pendiente de aprobación',
      'LINKED': 'Vinculada',
      'FAILED': 'Fallida',
      'PAID': 'Pagada',
      'FUNDED': 'Ingreso confirmado',
      'ELIGIBLE': 'Habilitada',
      'AVAILABLE': 'Disponible',
      'UNAVAILABLE': 'Sin disponibilidad',
      'PAYMENT': 'Pago',
      'PAYOUT': 'Recepción',
      'KEEP_AGREEMENT': 'Mantener acuerdo',
      'EXTEND_CORRECTION': 'Ampliar corrección',
      'CANCEL_COLLABORATION': 'Cancelar colaboración',
      'AUTOMATIC': 'Automática',
      'MANUAL': 'Manual',
    }[value] ??
    value.replaceAll('_', ' ').toLowerCase();

class RemoteList<T> extends StatefulWidget {
  const RemoteList(
    this.title,
    this.load,
    this.card, {
    super.key,
    this.embedded = false,
    this.actions = const [],
  });
  final String title;
  final Future<PagedResult<T>> Function(int) load;
  final Widget Function(BuildContext, T) card;
  final bool embedded;
  final List<Widget> actions;
  @override
  State<RemoteList<T>> createState() => _RemoteListState<T>();
}

class _RemoteListState<T> extends State<RemoteList<T>> {
  int page = 0;
  late Future<PagedResult<T>> items = widget.load(page);
  void reload() => setState(() => items = widget.load(page));
  @override
  Widget build(BuildContext context) => Screen(
    widget.title,
    embedded: widget.embedded,
    children: [
      ...widget.actions,
      AsyncContent(
        items,
        (result) => [
          if (result.items.isEmpty) const Notice('Todavía no hay registros.'),
          for (final item in result.items) widget.card(context, item),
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
                onPressed: result.hasNext
                    ? () {
                        page++;
                        reload();
                      }
                    : null,
                child: const Text('Siguiente'),
              ),
              IconButton(
                onPressed: reload,
                tooltip: 'Actualizar',
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ],
        retry: reload,
      ),
    ],
  );
}

class OperationForm extends StatefulWidget {
  const OperationForm(
    this.title,
    this.fields,
    this.submit, {
    super.key,
    this.initial = const {},
    this.help,
    this.assetRepository,
    this.assetPath,
    this.choices = const {},
  });
  final String title;
  final Map<String, String> fields;
  final Map<String, String> initial;
  final String? help;
  final PrivateAssetRepository? assetRepository;
  final String? assetPath;
  final Map<String, Map<String, String>> choices;
  final Future<void> Function(Map<String, String>, String requestId) submit;
  @override
  State<OperationForm> createState() => _OperationFormState();
}

class _OperationFormState extends State<OperationForm>
    with FormStateActions<OperationForm> {
  late final entries = {
    for (final key in widget.fields.keys)
      key: TextEditingController(text: widget.initial[key]),
  };
  String? requestId;
  List<PrivateAsset> attachments = [];
  bool uploading = false;
  @override
  void dispose() {
    for (final field in entries.values) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> submit() => run(() async {
    requestId ??= const Uuid().v4();
    try {
      await widget.submit({
        for (final entry in entries.entries) entry.key: entry.value.text.trim(),
        '_assets': attachments.map((asset) => asset.id).join(','),
      }, requestId!);
    } on Failure catch (error) {
      if (!error.uncertain &&
          error.status != 409 &&
          (error.status == null || error.status! < 500)) {
        setState(() => requestId = null);
      }
      rethrow;
    } on FormatException {
      if (mounted) setState(() => requestId = null);
      rethrow;
    }
    if (mounted) {
      notify(context, 'Cambios guardados.');
      Navigator.pop(context, true);
    }
  });
  @override
  Widget build(BuildContext context) => Screen(
    widget.title,
    children: [
      if (widget.help != null) Notice(widget.help!),
      ...feedback,
      for (final entry in entries.entries)
        if ((widget.choices[entry.key] ?? defaultChoices(entry.key))
            case final options?)
          DropdownButtonFormField<String>(
            initialValue: options.containsKey(entry.value.text)
                ? entry.value.text
                : null,
            decoration: InputDecoration(labelText: widget.fields[entry.key]!),
            items: [
              for (final option in options.entries)
                DropdownMenuItem(value: option.key, child: Text(option.value)),
            ],
            onChanged: busy || requestId != null
                ? null
                : (value) => entry.value.text = value ?? '',
          )
        else
          Entry(
            widget.fields[entry.key]!,
            entry.value,
            lines:
                [
                  'description',
                  'notes',
                  'metrics',
                  'evidence',
                ].contains(entry.key)
                ? 3
                : 1,
            enabled: !busy && requestId == null,
          ),
      if (widget.assetRepository != null && widget.assetPath != null)
        AbsorbPointer(
          absorbing: busy || requestId != null,
          child: AssetPicker(
            widget.assetRepository!,
            widget.assetPath!,
            (assets) => attachments = assets,
            onBusy: (value) {
              if (mounted) setState(() => uploading = value);
            },
          ),
        ),
      if (requestId != null && !busy)
        const Notice(
          'Puedes reintentar la misma operación. Consulta el estado si hay un conflicto.',
        ),
      ActionButton('Confirmar', busy || uploading ? null : submit),
    ],
  );
}

Future<void> editOperation(
  BuildContext context,
  Widget form,
  VoidCallback reload,
) async {
  await Navigator.of(context)
      .push(MaterialPageRoute<bool>(builder: (_) => form));
  if (context.mounted) reload();
}

DateTime inputDate(String text) {
  final normalized = text.trim();
  final value = DateTime.tryParse(normalized);
  final parts = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?(?:Z|[+-]\d{2}:?\d{2})?$',
  ).firstMatch(normalized);
  if (value == null ||
      parts == null ||
      int.parse(parts[2]!) < 1 ||
      int.parse(parts[2]!) > 12 ||
      int.parse(parts[3]!) < 1 ||
      int.parse(parts[3]!) >
          DateTime(int.parse(parts[1]!), int.parse(parts[2]!) + 1, 0).day ||
      int.parse(parts[4]!) > 23 ||
      int.parse(parts[5]!) > 59 ||
      int.parse(parts[6] ?? '0') > 59) {
    throw const Failure(
      'Ingresa una fecha válida con formato AAAA-MM-DD HH:mm.',
    );
  }
  return value.toUtc();
}

Map<String, String>? defaultChoices(String field) => switch (field) {
  'category' => const {
    'CONDITIONS': 'Condiciones',
    'DELIVERABLE': 'Entrega',
    'COMPENSATION': 'Compensación',
    'OTHER': 'Otro',
  },
  'outcome' => const {
    'KEEP_AGREEMENT': 'Mantener acuerdo',
    'EXTEND_CORRECTION': 'Ampliar corrección',
    'CANCEL_COLLABORATION': 'Cancelar colaboración',
  },
  'type' => const {'INQUIRY': 'Consulta', 'CODE_REDEMPTION': 'Canje de código'},
  _ => null,
};
