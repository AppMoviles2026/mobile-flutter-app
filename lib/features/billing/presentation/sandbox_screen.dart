import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../../core/application/private_store.dart';
import '../../../core/domain/failure.dart';
import '../../../core/presentation/ui.dart';
import '../../../core/presentation/workspace_ui.dart';
import '../domain/sandbox_billing.dart';

Future<void> openPayPal(Uri url) async {
  if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
    throw const Failure('No se pudo abrir PayPal.');
  }
}

class BillingWorkspace extends StatefulWidget {
  const BillingWorkspace(
    this.repository,
    this.store,
    this.owner,
    this.brand, {
    super.key,
    this.authorizationId,
    this.subscriptionId,
  });
  final SandboxBillingRepository repository;
  final PrivateStore store;
  final String owner;
  final bool brand;
  final String? authorizationId, subscriptionId;
  @override
  State<BillingWorkspace> createState() => _BillingWorkspaceState();
}

class _BillingWorkspaceState extends State<BillingWorkspace>
    with FormStateActions<BillingWorkspace>, WidgetsBindingObserver {
  late Future<PagedResult<BillingMethod>> methods = widget.repository.methods(
    0,
  );
  Future<Subscription>? subscription;
  Future<List<SubscriptionPlan>>? plans;
  BillingAuthorization? authorization;
  String? methodId;
  bool pendingLoaded = false;
  String get pendingKey => 'collabpro.billing.${widget.owner}';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    reloadData();
    restorePending();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !busy) run(check);
  }

  void reloadData() {
    methods = widget.repository.methods(0);
    if (widget.brand) {
      subscription = widget.subscriptionId == null
          ? widget.repository.currentSubscription()
          : widget.repository.subscription(widget.subscriptionId!);
      plans = widget.repository.plans();
    }
  }

  void reload() => setState(reloadData);
  Future<void> restorePending() => run(() async {
    final saved = await widget.store.read(pendingKey);
    final id =
        widget.authorizationId ??
        (saved == null
            ? null
            : (jsonDecode(saved) as Map)['authorizationId'] as String?);
    if (id != null) {
      final value = await widget.repository.authorization(id);
      if (mounted) setState(() => authorization = value);
    }
    if (mounted) setState(() => pendingLoaded = true);
  });
  Future<void> check() async {
    if (authorization != null) {
      final value = await widget.repository.authorization(authorization!.id);
      if (mounted) setState(() => authorization = value);
    }
    if (mounted) reload();
  }

  Future<void> beginLink() => run(() async {
    final saved = await widget.store.read(pendingKey);
    final previous = saved == null ? null : jsonDecode(saved) as Map;
    final request = previous?['requestId'] as String? ?? const Uuid().v4();
    await widget.store.write(pendingKey, jsonEncode({'requestId': request}));
    final value = await widget.repository.beginLink(request);
    await widget.store.write(
      pendingKey,
      jsonEncode({'requestId': request, 'authorizationId': value.id}),
    );
    if (mounted) setState(() => authorization = value);
    if (value.url != null) await openPayPal(value.url!);
  });
  @override
  Widget build(BuildContext context) => Screen(
    widget.brand ? 'Pagos y suscripción' : 'Cuenta receptora',
    children: [
      ...feedback,
      const Notice('PayPal Sandbox · Usa una cuenta de prueba del proveedor.'),
      AsyncContent(
        methods,
        (page) => [
          for (final method in page.items)
            Panel(
              method.label,
              children: [
                Text(statusLabel(method.purpose)),
                Text(statusLabel(method.status)),
                if (widget.brand && method.status == 'ACTIVE')
                  ActionButton(
                    methodId == method.id
                        ? 'Medio seleccionado'
                        : 'Usar para pagos',
                    busy ? null : () => setState(() => methodId = method.id),
                    secondary: methodId != method.id,
                  ),
                ActionButton(
                  'Validar medio',
                  busy
                      ? null
                      : () => run(() async {
                          await widget.repository.validateMethod(method.id);
                          if (context.mounted) {
                            notify(context, 'Medio validado.');
                          }
                        }),
                  secondary: true,
                ),
              ],
            ),
          if (page.items.isEmpty)
            const Notice('Todavía no tienes un medio vinculado.'),
        ],
        retry: reload,
      ),
      if (authorization case final pending?)
        Panel(
          'Autorización',
          children: [
            Text(statusLabel(pending.status)),
            Text('Vence ${displayDate(pending.expiresAt)}'),
            if (pending.error != null) Text(statusLabel(pending.error!)),
            if (pending.url != null && !pending.terminal)
              ActionButton(
                'Continuar en PayPal',
                busy ? null : () => run(() => openPayPal(pending.url!)),
              ),
            ActionButton(
              'Consultar autorización',
              busy ? null : () => run(check),
              secondary: true,
            ),
            if (!pending.terminal)
              ActionButton(
                'Cancelar autorización',
                busy
                    ? null
                    : () => run(() async {
                        final value = await widget.repository.cancelLink(
                          pending.id,
                        );
                        if (mounted) setState(() => authorization = value);
                      }),
                secondary: true,
              ),
            if (pending.terminal)
              ActionButton(
                'Nueva vinculación',
                busy
                    ? null
                    : () => run(() async {
                        await widget.store.delete(pendingKey);
                        if (mounted) setState(() => authorization = null);
                      }),
                secondary: true,
              ),
          ],
        ),
      if (authorization == null)
        ActionButton(
          'Vincular PayPal',
          busy || !pendingLoaded ? null : beginLink,
        ),
      if (!pendingLoaded)
        ActionButton(
          'Reintentar carga de vinculación',
          busy ? null : restorePending,
          secondary: true,
        ),
      if (subscription != null)
        AsyncContent(
          subscription!,
          (value) => [
            Panel(
              value.planName ?? 'Suscripción',
              children: [
                Text(statusLabel(value.status)),
                Text(
                  value.benefitsActive
                      ? 'Beneficios activos'
                      : 'Beneficios pendientes',
                ),
                ...value.benefits.map(Text.new),
                if (value.paidThrough != null)
                  Text('Pagada hasta ${displayDate(value.paidThrough)}'),
                if (value.error != null) Text(statusLabel(value.error!)),
                if (value.url != null)
                  ActionButton(
                    'Continuar aprobación',
                    busy ? null : () => run(() => openPayPal(value.url!)),
                  ),
                if (value.id != null) ...[
                  ActionButton(
                    'Actualizar suscripción',
                    busy
                        ? null
                        : () => run(() async {
                            final checked = await widget.repository
                                .refreshSubscription(value.id!);
                            if (mounted) {
                              setState(
                                () => subscription = Future.value(checked),
                              );
                            }
                          }),
                    secondary: true,
                  ),
                  if ([
                    'APPROVAL_PENDING',
                    'CANCEL_PENDING',
                  ].contains(value.status))
                    ActionButton(
                      'Recuperar aprobación',
                      busy
                          ? null
                          : () => run(() async {
                              final checked = await widget.repository
                                  .resumeSubscription(value.id!, value.version);
                              if (mounted) {
                                setState(
                                  () => subscription = Future.value(checked),
                                );
                              }
                              if (checked.url != null) {
                                await openPayPal(checked.url!);
                              }
                            }),
                      secondary: true,
                    ),
                  if (!value.canStart)
                    ActionButton(
                      'Cancelar suscripción',
                      busy
                          ? null
                          : () => editOperation(
                              context,
                              OperationForm('Cancelar suscripción', const {}, (
                                _,
                                _,
                              ) async {
                                await widget.repository.cancelSubscription(
                                  value.id!,
                                );
                              }),
                              reload,
                            ),
                      secondary: true,
                    ),
                ],
                if (value.canStart && plans != null)
                  AsyncContent(
                    plans!,
                    (available) => [
                      for (final plan in available)
                        Panel(
                          plan.name,
                          children: [
                            Text(plan.description),
                            Text('${plan.currency} ${plan.amount}'),
                            ...plan.benefits.map(Text.new),
                            ActionButton(
                              'Elegir plan',
                              busy || !plan.available || methodId == null
                                  ? null
                                  : () => editOperation(
                                      context,
                                      OperationForm(
                                        'Confirmar suscripción',
                                        const {},
                                        (_, request) async {
                                          final result = await widget.repository
                                              .beginSubscription(
                                                plan.id,
                                                methodId!,
                                                request,
                                              );
                                          if (mounted) {
                                            setState(
                                              () => subscription = Future.value(
                                                result,
                                              ),
                                            );
                                          }
                                          if (result.url != null) {
                                            await openPayPal(result.url!);
                                          }
                                        },
                                      ),
                                      reload,
                                    ),
                            ),
                          ],
                        ),
                    ],
                  ),
              ],
            ),
            ActionButton(
              'Historial de suscripciones',
              () => openPage(
                context,
                RemoteList<Subscription>(
                  'Suscripciones',
                  widget.repository.subscriptions,
                  (context, item) => Panel(
                    item.planName ?? 'Suscripción',
                    children: [
                      Text(statusLabel(item.status)),
                      if (item.paidThrough != null)
                        Text(displayDate(item.paidThrough)),
                    ],
                  ),
                ),
              ),
              secondary: true,
            ),
          ],
          retry: reload,
        ),
      ActionButton('Actualizar', busy ? null : reload, secondary: true),
    ],
  );
}

class CompensationScreen extends StatefulWidget {
  const CompensationScreen(
    this.repository,
    this.collaboration,
    this.brand, {
    super.key,
  });
  final SandboxBillingRepository repository;
  final String collaboration;
  final bool brand;
  @override
  State<CompensationScreen> createState() => _CompensationScreenState();
}

class _CompensationScreenState extends State<CompensationScreen> {
  late Future<BillingCompensation> value = widget.repository.compensation(
    widget.collaboration,
  );
  late Future<PagedResult<BillingMethod>> methods = widget.repository.methods(
    0,
  );
  String? methodId;
  void reload() => setState(
    () => value = widget.repository.compensation(widget.collaboration),
  );
  @override
  Widget build(BuildContext context) => Screen(
    'Compensación',
    children: [
      const Notice('PayPal Sandbox'),
      AsyncContent(
        value,
        (record) => [
          Panel(
            '${record.currency} ${record.amount}',
            children: [
              Text(record.description),
              Text(statusLabel(record.status)),
              if (record.fundingStatus != null)
                Text('Ingreso · ${statusLabel(record.fundingStatus!)}'),
              if (record.payoutStatus != null)
                Text('Envío al creador · ${statusLabel(record.payoutStatus!)}'),
              if (record.reason != null) Text(statusLabel(record.reason!)),
            ],
          ),
          if (widget.brand && record.actions.contains('INITIATE_PAYMENT')) ...[
            if (!record.funded)
              AsyncContent(
                methods,
                (page) => [
                  for (final method in page.items.where(
                    (m) => m.status == 'ACTIVE' && m.purpose == 'PAYMENT',
                  ))
                    ActionButton(
                      method.label,
                      () => setState(() => methodId = method.id),
                      secondary: methodId != method.id,
                    ),
                ],
              ),
            ActionButton(
              record.funded ? 'Enviar compensación' : 'Iniciar pago',
              !record.funded && methodId == null
                  ? null
                  : () => editOperation(
                      context,
                      OperationForm('Confirmar operación', const {}, (
                        _,
                        request,
                      ) async {
                        final result = await widget.repository.beginPayment(
                          record,
                          methodId,
                          request,
                        );
                        if (result.url != null) await openPayPal(result.url!);
                      }),
                      reload,
                    ),
            ),
          ],
          if (record.url != null)
            ActionButton(
              'Continuar en PayPal',
              () => editOperation(
                context,
                OperationForm(
                  'Abrir PayPal',
                  const {},
                  (_, _) => openPayPal(record.url!),
                ),
                reload,
              ),
              secondary: true,
            ),
          if (widget.brand &&
              record.actions.contains('CONFIRM_FUNDING') &&
              !record.funded)
            ActionButton(
              'Confirmar ingreso',
              () => editOperation(
                context,
                OperationForm('Confirmar ingreso', const {}, (
                  _,
                  request,
                ) async {
                  await widget.repository.confirmPayment(record, request);
                }),
                reload,
              ),
            ),
          ActionButton(
            'Actualizar estado del envío',
            () => editOperation(
              context,
              OperationForm('Actualizar estado', const {}, (_, _) async {
                await widget.repository.refreshPayment(record.collaboration);
              }),
              reload,
            ),
            secondary: true,
          ),
          ActionButton(
            'Historial financiero',
            () => openPage(
              context,
              RemoteList<CompensationAudit>(
                'Historial financiero',
                (page) => widget.repository.compensationHistory(
                  record.collaboration,
                  page,
                ),
                (context, item) => Panel(
                  statusLabel(item.type),
                  children: [Text(displayDate(item.time))],
                ),
              ),
            ),
            secondary: true,
          ),
          ActionButton('Consultar estado', reload, secondary: true),
        ],
        retry: reload,
      ),
    ],
  );
}
