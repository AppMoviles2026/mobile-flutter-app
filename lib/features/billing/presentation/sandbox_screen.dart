import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/domain/failure.dart';
import '../../../core/presentation/ui.dart';
import '../../../core/presentation/automatic_refresh.dart';
import '../../../core/presentation/workspace_ui.dart';
import '../application/billing_commands.dart';
import '../application/paypal_links.dart';
import '../domain/sandbox_billing.dart';

String billingFailureMessage(Failure failure) => switch (failure.code) {
  'METHOD_REQUIRED' => 'Falta una cuenta PayPal activa para continuar. La empresa debe vincular su cuenta en Inicio → Pagos y suscripción. Para pagar una colaboración, el creador también debe vincular la suya en Inicio → Cuenta receptora. Después vuelve a intentar la operación.',
  'CONCURRENT_UPDATE' => 'El estado cambió. Espera la actualización automática, revisa el nuevo estado y vuelve a confirmar.',
  'AWAITING_APPROVAL' => 'Primero abre PayPal y aprueba la orden con la cuenta Sandbox vinculada. Después regresa y confirma el ingreso.',
  'PROVIDER_NOT_CONFIGURED' => 'Esta opción de PayPal Sandbox no está disponible. Debe revisarse la configuración del servicio.',
  'PROVIDER_PERMISSION_REQUIRED' => 'La aplicación de PayPal Sandbox no tiene habilitado el permiso necesario. Debe revisarse su configuración en PayPal Developer.',
  'PROVIDER_UNAVAILABLE' => 'PayPal Sandbox no respondió. Revisa el estado de la operación antes de volver a intentarlo.',
  'PROVIDER_ACCOUNT_MISMATCH' || 'OWNERSHIP_CONFLICT' => 'La cuenta PayPal no coincide con la vinculada. Abre PayPal con la cuenta Sandbox que vinculaste en CollabPro.',
  _ => failure.message,
};

Future<void> openPayPal(Uri url) async {
  paypalApproval(url.toString());
  if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
    throw const Failure('No se pudo abrir PayPal.');
  }
}

Future<bool> confirmFinancial(
  BuildContext context,
  String title,
  String detail,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    ) ??
    false;

Future<void> confirmThen(
  BuildContext context,
  String title,
  String detail,
  Future<void> Function() action,
) async {
  if (!await confirmFinancial(context, title, detail) || !context.mounted) {
    return;
  }
  await action();
}

List<Widget> subscriptionFacts(Subscription value) => [
  Text(statusLabel(value.status)),
  if (value.planName != null) Text(value.planName!),
  if (value.amount != null) Text('${value.currency ?? ''} ${value.amount}'),
  Text('${value.provider} · ${value.environment}'),
  if (value.status != 'NONE')
    Text(value.benefitsActive ? 'Beneficios activos' : 'Beneficios pendientes'),
  if (value.benefitsActive) ...value.benefits.map(Text.new),
  if (value.paidThrough != null)
    Text('Pagada hasta ${displayDate(value.paidThrough)}'),
  if (value.consentExpiresAt != null)
    Text('Vence la aprobación ${displayDate(value.consentExpiresAt)}'),
  if (value.lastCheckedAt != null)
    Text('Última consulta ${displayDate(value.lastCheckedAt)}'),
  if (value.providerStatus != null)
    Text('Proveedor · ${statusLabel(value.providerStatus!)}'),
  if (value.error != null) Text(statusLabel(value.error!)),
];

class PendingBillingPanel extends StatefulWidget {
  const PendingBillingPanel(
    this.commands,
    this.reload, {
    super.key,
    this.collaboration,
  });
  final BillingCommands commands;
  final VoidCallback reload;
  final String? collaboration;
  @override
  State<PendingBillingPanel> createState() => _PendingBillingPanelState();
}

class _PendingBillingPanelState extends State<PendingBillingPanel>
    with
        FormStateActions<PendingBillingPanel>,
        AutomaticRefresh<PendingBillingPanel> {
  @override
  bool get automaticRefreshEnabled =>
      !busy && !widget.commands.busy && widget.commands.pending != null;
  @override
  Future<void> refreshAutomatically() async {
    final generation = refreshGeneration;
    await widget.commands.consultPending();
    if (automaticRefreshVisible && generation == refreshGeneration) {
      widget.reload();
    }
  }

  @override
  void automaticRefreshFailed(Object failure) =>
      setState(() => error = errorText(failure));
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.commands,
    builder: (context, _) {
      final command = widget.commands.pending;
      if (command == null) return const SizedBox.shrink();
      final blocked = busy || widget.commands.busy;
      return Panel(
        'Operación sin confirmar',
        children: [
          Text(switch (command.action) {
            BillingAction.link => 'Vinculación de PayPal',
            BillingAction.subscribe => 'Inicio de suscripción',
            BillingAction.fund => 'Inicio de pago',
            BillingAction.confirm => 'Confirmación de ingreso',
          }),
          const Notice(
            'Recupera el intento original antes de iniciar otra operación financiera.',
          ),
          ...feedback,
          ActionButton(
            'Recuperar operación original',
            blocked
                ? null
                : () => run(() async {
                    try {
                      await widget.commands.retry();
                    } finally {
                      if (mounted) widget.reload();
                    }
                  }),
          ),
          if ([
                BillingAction.fund,
                BillingAction.confirm,
              ].contains(command.action) &&
              command.target != widget.collaboration)
            ActionButton(
              'Ver compensación pendiente',
              () => openPage(
                context,
                CompensationScreen(
                  widget.commands,
                  command.target,
                  widget.commands.brand,
                ),
              ),
              secondary: true,
            ),
          if ([
                BillingAction.link,
                BillingAction.subscribe,
              ].contains(command.action) &&
              widget.collaboration != null)
            ActionButton(
              'Ir a pagos y suscripción',
              () => openPage(
                context,
                BillingWorkspace(widget.commands, widget.commands.brand),
              ),
              secondary: true,
            ),
        ],
      );
    },
  );
}

class BillingWorkspace extends StatefulWidget {
  const BillingWorkspace(
    this.commands,
    this.brand, {
    super.key,
    this.authorizationId,
    this.subscriptionId,
  });
  final BillingCommands commands;
  final bool brand;
  final String? authorizationId, subscriptionId;
  @override
  State<BillingWorkspace> createState() => _BillingWorkspaceState();
}

class _BillingWorkspaceState extends State<BillingWorkspace>
    with FormStateActions<BillingWorkspace>, WidgetsBindingObserver {
  SandboxBillingRepository get repository => widget.commands.repository;
  int methodPage = 0;
  String? selectedMethod;
  Future<PagedResult<BillingMethod>>? methods;
  Future<List<BillingMethod>>? usable;
  Future<BillingAuthorization?>? authorization;
  Future<Subscription>? subscription;
  Future<List<SubscriptionPlan>>? plans;
  Timer? refreshTimer;
  bool refreshing = false;
  int revision = 0;
  bool get canRefresh =>
      mounted &&
      !busy &&
      widget.commands.loaded &&
      !widget.commands.busy &&
      widget.commands.isActive() &&
      widget.commands.expiresAt.isAfter(DateTime.now()) &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      ModalRoute.of(context)?.isCurrent == true;
  bool get enabled =>
      !busy &&
      widget.commands.loaded &&
      !widget.commands.busy &&
      widget.commands.pending == null;
  @override
  void initState() {
    super.initState();
    widget.commands.addListener(changed);
    WidgetsBinding.instance.addObserver(this);
    scheduleRefresh();
    Future.microtask(() {
      if (mounted) initialize();
    });
  }

  void changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    widget.commands.removeListener(changed);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> initialize() => run(() async {
    await widget.commands.restore();
    if (mounted) reload();
  });
  void reload() {
    revision++;
    setState(() {
      methods = repository.methods(methodPage);
      final id = widget.commands.authorizationId ?? widget.authorizationId;
      authorization = id == null
          ? Future.value(null)
          : repository.authorization(id);
      if (widget.brand) {
        usable = null;
        subscription = repository.currentSubscription();
        plans = null;
      }
    });
  }

  void scheduleRefresh() {
    refreshTimer?.cancel();
    refreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      refreshPending();
    });
  }

  Future<void> refreshPending() async {
    if (!canRefresh || refreshing || authorization == null) return;
    refreshing = true;
    final currentRevision = revision;
    try {
      var waiting = true;
      BillingAuthorization? previous;
      try {
        previous = await authorization;
        final current = await subscription;
        waiting =
            previous?.terminal == false ||
            const {
              'PREPARING',
              'APPROVAL_PENDING',
              'PAYMENT_PENDING',
              'CANCEL_PENDING',
            }.contains(current?.status);
      } on Object {
        // Si falló la consulta anterior, vuelve a leer sin repetir la operación.
      }
      if (!waiting || !canRefresh || currentRevision != revision) return;
      if (widget.commands.pending?.resource != null) {
        await widget.commands.consultPending();
      }
      if (!canRefresh || currentRevision != revision) return;
      final id = widget.commands.authorizationId ?? widget.authorizationId;
      final nextAuthorization = id == null
          ? null
          : await repository.authorization(id);
      if (!canRefresh || currentRevision != revision) return;
      final nextSubscription = widget.brand
          ? await repository.currentSubscription()
          : null;
      if (!canRefresh || currentRevision != revision) return;
      final nextMethods = await repository.methods(methodPage);
      if (!canRefresh || currentRevision != revision) return;
      setState(() {
        authorization = Future.value(nextAuthorization);
        methods = Future.value(nextMethods);
        if (nextSubscription != null) {
          subscription = Future.value(nextSubscription);
        }
        if (previous?.status != nextAuthorization?.status) usable = null;
      });
    } on Object catch (failure) {
      if (canRefresh && currentRevision == revision) {
        setState(() => error = errorText(failure));
      }
    } finally {
      refreshing = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    refreshTimer?.cancel();
    if (state == AppLifecycleState.resumed) scheduleRefresh();
    if (state == AppLifecycleState.resumed && canRefresh && !refreshing) {
      run(() async {
        await widget.commands.checkBrowserReturn();
        if (mounted) reload();
      });
    }
  }

  Future<void> start(
    String label,
    String detail,
    PendingBillingCommand command,
  ) => confirmThen(
    context,
    label,
    detail,
    () => run(() async {
      try {
        await widget.commands.start(command);
      } on Failure catch (failure) {
        throw Failure(
          billingFailureMessage(failure),
          status: failure.status,
          fields: failure.fields,
          uncertain: failure.uncertain,
          code: failure.code,
        );
      } finally {
        if (mounted) reload();
      }
    }),
  );
  Future<void> approve(String host, String id, Uri url) => run(
    () => widget.commands.openBrowser(PayPalReturn(host, id), url, openPayPal),
  );
  @override
  Widget build(BuildContext context) => Screen(
    widget.brand ? 'Pagos y suscripción' : 'Cuenta receptora',
    children: [
      ...feedback,
      const Notice('PayPal Sandbox · Usa una cuenta de prueba del proveedor.'),
      PendingBillingPanel(widget.commands, reload),
      if (!widget.commands.loaded)
        ActionButton('Reintentar carga de pagos', busy ? null : initialize),
      if (methods != null)
        AsyncContent(
          methods!,
          (page) => [
            for (final method in page.items)
              Panel(
                method.label,
                children: [
                  Text(statusLabel(method.purpose)),
                  Text(statusLabel(method.status)),
                  Text('${method.provider} · ${method.environment}'),
                  if (method.linkedAt != null)
                    Text('Vinculada ${displayDate(method.linkedAt)}'),
                  if (method.status == 'ACTIVE' &&
                      method.purpose == (widget.brand ? 'PAYMENT' : 'PAYOUT'))
                    ActionButton(
                      'Validar medio',
                      enabled
                          ? () => run(() async {
                              await repository.validateMethod(method.id);
                              if (context.mounted) {
                                notify(context, 'Medio validado.');
                              }
                            })
                          : null,
                      secondary: true,
                    ),
                ],
              ),
            if (page.items.isEmpty)
              const Notice('No hay medios en esta página.'),
            Text('Página ${page.index + 1} · ${page.total} registros'),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: busy || methodPage == 0
                      ? null
                      : () {
                          methodPage--;
                          reload();
                        },
                  child: const Text('Medios anteriores'),
                ),
                OutlinedButton(
                  onPressed: busy || !page.hasNext
                      ? null
                      : () {
                          methodPage++;
                          reload();
                        },
                  child: const Text('Más medios'),
                ),
              ],
            ),
          ],
          retry: reload,
        ),
      if (authorization != null)
        AsyncContent(
          authorization!,
          (record) => [
            if (record != null)
              Panel(
                'Autorización',
                children: [
                  Text(statusLabel(record.status)),
                  Text('${record.provider} · ${record.environment}'),
                  if (record.purpose != null)
                    Text(statusLabel(record.purpose!)),
                  Text('Vence ${displayDate(record.expiresAt)}'),
                  if (record.error != null) Text(statusLabel(record.error!)),
                  if (record.status == 'PENDING_APPROVAL' &&
                      record.expiresAt.isAfter(DateTime.now()) &&
                      record.url != null)
                    ActionButton(
                      'Continuar en PayPal',
                      enabled
                          ? () => approve(
                              'billing-return',
                              record.id,
                              record.url!,
                            )
                          : null,
                    ),
                  if (!record.terminal)
                    ActionButton(
                      'Cancelar autorización',
                      enabled
                          ? () => confirmThen(
                              context,
                              'Cancelar autorización',
                              'Se cancelará este intento de vinculación.',
                              () => run(() async {
                                await repository.cancelLink(record.id);
                                if (mounted) reload();
                              }),
                            )
                          : null,
                      secondary: true,
                    ),
                ],
              ),
            if (record == null || record.terminal)
              ActionButton(
                record == null ? 'Vincular PayPal' : 'Nueva vinculación',
                enabled
                    ? () => start(
                        'Vincular PayPal',
                        'Se preparará la vinculación con tu cuenta de PayPal Sandbox.',
                        PendingBillingCommand(
                          BillingAction.link,
                          widget.commands.owner,
                        ),
                      )
                    : null,
              ),
          ],
          retry: reload,
        ),
      if (subscription != null)
        AsyncContent(
          subscription!,
          (value) => [
            Panel(
              'Suscripción',
              children: [
                ...subscriptionFacts(value),
                if (value.id != null) ...[
                  if (value.status == 'APPROVAL_PENDING' &&
                      value.url != null &&
                      value.consentExpiresAt?.isAfter(DateTime.now()) == true)
                    ActionButton(
                      'Continuar aprobación',
                      enabled
                          ? () => approve(
                              'subscription-return',
                              value.id!,
                              value.url!,
                            )
                          : null,
                    ),
                  if ([
                    'APPROVAL_PENDING',
                    'CANCEL_PENDING',
                  ].contains(value.status))
                    ActionButton(
                      'Recuperar aprobación',
                      enabled
                          ? () => run(() async {
                              await repository.resumeSubscription(
                                value.id!,
                                value.version,
                              );
                              if (mounted) reload();
                            })
                          : null,
                      secondary: true,
                    ),
                  if (!value.canStart)
                    ActionButton(
                      'Cancelar suscripción',
                      enabled
                          ? () => confirmThen(
                              context,
                              'Cancelar suscripción',
                              'Se solicitará cancelar esta suscripción.',
                              () => run(() async {
                                await repository.cancelSubscription(value.id!);
                                if (mounted) reload();
                              }),
                            )
                          : null,
                      secondary: true,
                    ),
                ],
              ],
            ),
            if (value.canStart)
              AsyncContent(usable ??= widget.commands.usableMethods(), (
                available,
              ) {
                final method = available.length == 1
                    ? available.single
                    : available
                          .where((m) => m.id == selectedMethod)
                          .firstOrNull;
                return [
                  if (available.isEmpty)
                    const Notice(
                      'Vincula un medio de pago de empresa para continuar.',
                    ),
                  if (available.isNotEmpty)
                    DropdownButtonFormField<String>(
                      key: ValueKey(method?.id),
                      initialValue: method?.id,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Medio para la suscripción',
                      ),
                      items: [
                        for (final item in available)
                          DropdownMenuItem(
                            value: item.id,
                            child: Text(item.label),
                          ),
                      ],
                      onChanged: enabled
                          ? (value) => setState(() => selectedMethod = value)
                          : null,
                    ),
                  AsyncContent(
                    plans ??= repository.plans(),
                    (catalog) => [
                      for (final plan in catalog)
                        Panel(
                          plan.name,
                          children: [
                            Text(plan.description),
                            Text(
                              '${plan.currency} ${plan.amount} · ${plan.interval == 'MONTH' ? 'al mes' : plan.interval}',
                            ),
                            if (plan.demonstration)
                              const Text('Plan de demostración'),
                            ...plan.benefits.map(Text.new),
                            if (plan.error != null)
                              Text(statusLabel(plan.error!)),
                            ActionButton(
                              'Elegir plan',
                              !enabled || !plan.available || method == null
                                  ? null
                                  : () => start(
                                      'Confirmar suscripción',
                                      '${plan.name} · ${plan.currency} ${plan.amount}. Medio: ${method.label}.',
                                      PendingBillingCommand(
                                        BillingAction.subscribe,
                                        widget.commands.owner,
                                        method: method.id,
                                        plan: plan.id,
                                      ),
                                    ),
                            ),
                          ],
                        ),
                    ],
                    retry: reload,
                  ),
                ];
              }, retry: reload),
            ActionButton(
              'Historial de suscripciones',
              () => openPage(
                context,
                RemoteList<Subscription>(
                  'Suscripciones',
                  repository.subscriptions,
                  (context, item) => Panel(
                    item.planName ?? 'Suscripción',
                    onTap: item.id == null
                        ? null
                        : () => openPage(
                            context,
                            SubscriptionDetail(repository, item.id!),
                          ),
                    children: subscriptionFacts(item),
                  ),
                ),
              ),
              secondary: true,
            ),
            if (widget.subscriptionId != null)
              ActionButton(
                'Ver suscripción del retorno',
                () => openPage(
                  context,
                  SubscriptionDetail(repository, widget.subscriptionId!),
                ),
                secondary: true,
              ),
          ],
          retry: reload,
        ),
    ],
  );
}

class SubscriptionDetail extends StatelessWidget {
  const SubscriptionDetail(this.repository, this.id, {super.key});
  final SandboxBillingRepository repository;
  final String id;
  @override
  Widget build(BuildContext context) => Screen(
    'Detalle de suscripción',
    children: [
      AsyncContent(
        repository.subscription(id),
        (value) => subscriptionFacts(value),
        load: () => repository.subscription(id),
      ),
    ],
  );
}

class CompensationScreen extends StatefulWidget {
  const CompensationScreen(
    this.commands,
    this.collaboration,
    this.brand, {
    super.key,
  });
  final BillingCommands commands;
  final String collaboration;
  final bool brand;
  @override
  State<CompensationScreen> createState() => _CompensationScreenState();
}

class _CompensationScreenState extends State<CompensationScreen>
    with FormStateActions<CompensationScreen>, WidgetsBindingObserver {
  SandboxBillingRepository get repository => widget.commands.repository;
  Future<BillingCompensation>? value;
  Future<List<BillingMethod>>? methods;
  String? selectedMethod;
  Timer? refreshTimer;
  bool refreshing = false;
  int revision = 0;
  bool get canRefresh =>
      mounted &&
      !busy &&
      widget.commands.loaded &&
      !widget.commands.busy &&
      widget.commands.isActive() &&
      widget.commands.expiresAt.isAfter(DateTime.now()) &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      ModalRoute.of(context)?.isCurrent == true;
  bool get enabled =>
      !busy &&
      widget.commands.loaded &&
      !widget.commands.busy &&
      widget.commands.pending == null;
  @override
  void initState() {
    super.initState();
    widget.commands.addListener(changed);
    WidgetsBinding.instance.addObserver(this);
    scheduleRefresh();
    Future.microtask(() {
      if (mounted) initialize();
    });
  }

  void changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    widget.commands.removeListener(changed);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> initialize() => run(() async {
    await widget.commands.restore();
    if (mounted) reload();
  });
  void reload() {
    revision++;
    setState(() {
      value = repository.compensation(widget.collaboration);
      methods = null;
    });
  }

  void scheduleRefresh() {
    refreshTimer?.cancel();
    refreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      refreshPending();
    });
  }

  Future<void> refreshPending() async {
    if (!canRefresh || refreshing || value == null) return;
    refreshing = true;
    final currentRevision = revision;
    try {
      var waiting = true;
      try {
        final current = await value;
        waiting =
            current != null &&
            current.paymentApplicable &&
            !current.paid &&
            const {
              'AWAITING_COMPANY_APPROVAL',
              'CAPTURE_PENDING',
              'FUNDED',
              'PAYOUT_PENDING',
            }.contains(current.status);
      } on Object {
        // Reintenta la lectura cuando no se pudo obtener el estado anterior.
      }
      if (!waiting || !canRefresh || currentRevision != revision) return;
      final checked = await repository.compensation(widget.collaboration);
      if (!canRefresh || currentRevision != revision) return;
      setState(() {
        value = Future.value(checked);
      });
    } on Object catch (failure) {
      if (canRefresh && currentRevision == revision) {
        setState(() => error = errorText(failure));
      }
    } finally {
      refreshing = false;
    }
  }

  Future<void> refresh() => run(() async {
    revision++;
    final returned = await widget.commands.checkBrowserReturn();
    final record = returned?.compensation;
    final checked = record?.collaboration == widget.collaboration
        ? record!
        : await repository.refreshPayment(widget.collaboration);
    if (mounted) {
      setState(() {
        value = Future.value(checked);
      });
    }
  });
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    refreshTimer?.cancel();
    if (state == AppLifecycleState.resumed) scheduleRefresh();
    if (state == AppLifecycleState.resumed && canRefresh && !refreshing) {
      refresh();
    }
  }

  Future<void> start(
    String label,
    String detail,
    PendingBillingCommand command,
  ) => confirmThen(
    context,
    label,
    detail,
    () => run(() async {
      try {
        await widget.commands.start(command);
      } on Failure catch (failure) {
        throw Failure(
          billingFailureMessage(failure),
          status: failure.status,
          fields: failure.fields,
          uncertain: failure.uncertain,
          code: failure.code,
        );
      } finally {
        if (mounted) reload();
      }
    }),
  );
  @override
  Widget build(BuildContext context) => Screen(
    'Compensación',
    children: [
      ...feedback,
      const Notice('PayPal Sandbox'),
      PendingBillingPanel(
        widget.commands,
        reload,
        collaboration: widget.collaboration,
      ),
      if (!widget.commands.loaded)
        ActionButton('Reintentar carga de pagos', busy ? null : initialize),
      if (value != null)
        AsyncContent(
          value!,
          (record) => [
            Panel(
              '${record.currency} ${record.amount}',
              children: [
                Text(record.description),
                Text(statusLabel(record.status)),
                Text('${record.provider} · ${record.environment}'),
                if (record.type != null) Text(statusLabel(record.type!)),
                if (record.fundingStatus != null)
                  Text('Ingreso · ${statusLabel(record.fundingStatus!)}'),
                if (record.fundedAt != null)
                  Text('Ingreso confirmado ${displayDate(record.fundedAt)}'),
                if (record.payoutStatus != null)
                  Text(
                    'Envío al creador · ${statusLabel(record.payoutStatus!)}',
                  ),
                if (record.paidAt != null)
                  Text('Pagada ${displayDate(record.paidAt)}'),
                if (record.error != null) Text(statusLabel(record.error!)),
                if (record.reason != null) Text(statusLabel(record.reason!)),
                if (record.openIncidentCount > 0)
                  Text('${record.openIncidentCount} incidencias abiertas'),
              ],
            ),
            if (widget.brand &&
                record.canPay &&
                record.actions.contains('INITIATE_PAYMENT')) ...[
              if (!record.funded)
                const Notice(
                  'Para pagar, la empresa y el creador deben tener sus cuentas PayPal vinculadas. Al iniciar se prepara la orden; después debes abrir PayPal y aprobarla.',
                ),
              if (!record.funded)
                AsyncContent(methods ??= widget.commands.usableMethods(), (
                  available,
                ) {
                  final method = available.length == 1
                      ? available.single
                      : available
                            .where((m) => m.id == selectedMethod)
                            .firstOrNull;
                  return [
                    if (available.isEmpty)
                      const Notice(
                        'Vincula un medio de pago de empresa para continuar.',
                      ),
                    if (available.isNotEmpty)
                      DropdownButtonFormField<String>(
                        key: ValueKey(method?.id),
                        initialValue: method?.id,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Medio de pago',
                        ),
                        items: [
                          for (final item in available)
                            DropdownMenuItem(
                              value: item.id,
                              child: Text(item.label),
                            ),
                        ],
                        onChanged: enabled
                            ? (value) => setState(() => selectedMethod = value)
                            : null,
                      ),
                    ActionButton(
                      'Iniciar pago',
                      !enabled || method == null
                          ? null
                          : () => start(
                              'Iniciar pago Sandbox',
                              '${record.currency} ${record.amount}. Medio: ${method.label}. PayPal solicitará tu aprobación.',
                              PendingBillingCommand(
                                BillingAction.fund,
                                record.collaboration,
                                version: record.version,
                                method: method.id,
                              ),
                            ),
                    ),
                  ];
                }, retry: reload),
              if (record.funded)
                ActionButton(
                  'Enviar compensación',
                  enabled
                      ? () => start(
                          'Enviar compensación',
                          'El importe ya ingresó. Se solicitará el envío al creador sin iniciar otro cobro.',
                          PendingBillingCommand(
                            BillingAction.fund,
                            record.collaboration,
                            version: record.version,
                          ),
                        )
                      : null,
                ),
            ],
            if (widget.brand &&
                record.canPay &&
                record.actions.contains('CONFIRM_FUNDING') &&
                !record.funded) ...[
              if (record.url != null)
                const Notice(
                  'Orden preparada. Pulsa «Continuar en PayPal», autoriza el pago y regresa. Después pulsa «Confirmar ingreso».',
                )
              else
                const Notice(
                  'La aprobación de PayPal aún no está disponible. El estado se verifica automáticamente; revisa si aparece un motivo en esta pantalla.',
                ),
              if (record.url != null)
                ActionButton(
                  'Continuar en PayPal',
                  enabled
                      ? () => run(
                          () => widget.commands.openBrowser(
                            PayPalReturn(
                              'compensation-return',
                              record.collaboration,
                            ),
                            record.url!,
                            openPayPal,
                          ),
                        )
                      : null,
                  secondary: true,
                ),
              ActionButton(
                'Confirmar ingreso',
                enabled
                    ? () => start(
                        'Confirmar ingreso Sandbox',
                        'Confirma después de aprobar en PayPal. El envío al creador se verifica por separado.',
                        PendingBillingCommand(
                          BillingAction.confirm,
                          record.collaboration,
                          version: record.version,
                        ),
                      )
                    : null,
              ),
            ],
            if (widget.brand)
              ActionButton('Ir a medios de pago', () async {
                await Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BillingWorkspace(widget.commands, true),
                  ),
                );
                if (mounted) reload();
              }, secondary: true),
            ActionButton(
              'Historial financiero',
              () => openPage(
                context,
                RemoteList<CompensationAudit>(
                  'Historial financiero',
                  (page) => repository.compensationHistory(
                    record.collaboration,
                    page,
                  ),
                  (context, item) => Panel(
                    statusLabel(item.type),
                    children: [
                      Text(displayDate(item.time)),
                      Text(
                        item.actor == null
                            ? 'El sistema'
                            : item.actor == widget.commands.owner
                            ? 'Tú'
                            : 'Contraparte',
                      ),
                    ],
                  ),
                ),
              ),
              secondary: true,
            ),
          ],
          retry: reload,
        ),
    ],
  );
}
