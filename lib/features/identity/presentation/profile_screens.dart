import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/domain/failure.dart';
import '../../../core/presentation/ui.dart';
import '../../../core/presentation/automatic_refresh.dart';
import '../application/manage_profile.dart';
import '../domain/identity.dart';
import 'session_view_model.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen(
    this.model,
    this.social, {
    super.key,
    this.onBusinessProfile,
  });
  final SessionViewModel model;
  final SocialViewModel social;
  final VoidCallback? onBusinessProfile;

  @override
  Widget build(BuildContext context) {
    final account = model.session!.account;
    return Screen(
      account.isBrand ? 'Cuenta de empresa' : 'Perfil de creador',
      embedded: true,
      children: [
        Panel(
          account.name,
          icon: account.isBrand
              ? Icons.business_outlined
              : Icons.person_outline,
          tint: true,
          children: [
            Text(account.isBrand ? 'Empresa' : 'Creador'),
            Text(
              'Estado · ${account.status == 'ACTIVE' ? 'Activa' : account.status}',
            ),
          ],
        ),
        if (account.isBrand)
          ActionButton('Editar perfil empresarial', onBusinessProfile),
        if (!account.isBrand) ...[
          ActionButton(
            'Editar perfil',
            () => openPage(context, ProfileEditor(model)),
          ),
          ActionButton(
            'Cuentas sociales',
            () => openPage(context, SocialScreen(social)),
            secondary: true,
          ),
        ],
      ],
    );
  }
}

class ProfileEditor extends StatefulWidget {
  const ProfileEditor(this.model, {super.key});
  final SessionViewModel model;

  @override
  State<ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<ProfileEditor>
    with FormStateActions<ProfileEditor>, AutomaticRefresh<ProfileEditor> {
  late final profile = ManageProfile(
    widget.model.authentication.identity,
    widget.model.session!.token,
  );
  static const labels = [
    'Nombre público',
    'Biografía',
    'Nicho',
    'Descripción de audiencia',
    'Ubicación',
  ];
  final entries = List.generate(labels.length, (_) => TextEditingController());
  bool loaded = false;
  List<String>? savedValues;
  bool get dirty =>
      savedValues != null &&
      entries.indexed.any((entry) => entry.$2.text != savedValues![entry.$1]);

  @override
  bool get automaticRefreshEnabled => !busy && !dirty;
  @override
  Future<void> refreshAutomatically() async {
    final generation = refreshGeneration;
    final value = await profile.load();
    if (automaticRefreshVisible &&
        generation == refreshGeneration &&
        !busy &&
        !dirty) {
      show(value);
    }
  }

  @override
  void automaticRefreshFailed(Object failure) =>
      setState(() => error = errorText(failure));

  @override
  void initState() {
    super.initState();
    load();
  }

  void show(CreatorProfile value) {
    final values = [
      value.name,
      value.biography,
      value.niche,
      value.audience,
      value.location,
    ];
    savedValues = values;
    for (var index = 0; index < values.length; index++) {
      entries[index].text = values[index];
    }
    setState(() {
      loaded = true;
      error = null;
    });
  }

  Future<void> load() => run(() async {
    final value = await profile.load();
    if (mounted) show(value);
  });

  Future<void> save() => run(() async {
    final values = entries.map((c) => c.text.trim()).toList();
    final saved = await profile.save(
      CreatorProfile(
        name: values[0],
        biography: values[1],
        niche: values[2],
        audience: values[3],
        location: values[4],
      ),
    );
    if (!mounted) return;
    show(saved);
    notify(context, 'Perfil actualizado.');
    await widget.model.refreshAccount();
  });

  @override
  void dispose() {
    for (final entry in entries) {
      entry.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Screen(
    'Editar perfil de creador',
    children: [
      ...feedback,
      if (loaded) ...[
        for (var index = 0; index < labels.length; index++)
          Entry(
            labels[index],
            entries[index],
            lines: [1, 3].contains(index) ? 3 : 1,
            enabled: !busy,
          ),
        ActionButton('Guardar perfil', busy ? null : save),
      ],
      if (!loaded || dirty)
        ActionButton(
          loaded ? 'Descartar cambios' : 'Reintentar carga',
          busy ? null : load,
          secondary: true,
        ),
    ],
  );
}

class SocialViewModel extends ChangeNotifier {
  SocialViewModel(
    this.identity,
    this.token, {
    bool Function()? isActive,
    Future<void> Function(Uri)? openBrowser,
    Future<void> Function(Duration)? wait,
  }) : _isActive = isActive ?? (() => true),
       _openBrowser = openBrowser ?? _launchBrowser,
       _wait = wait ?? Future<void>.delayed;
  final IdentityRepository identity;
  final String token;
  final bool Function() _isActive;
  final Future<void> Function(Uri) _openBrowser;
  final Future<void> Function(Duration) _wait;
  final pending = <SocialPlatform, SocialAuthorization>{};
  final _checks = <String, Future<void>>{};
  String? status;
  String? errorCode;
  String? errorMessage;
  bool _disposed = false;
  bool get _active => !_disposed && _isActive();

  Future<List<SocialAccount>> load() => identity.socialAccounts(token);

  Future<void> authorize(SocialPlatform platform) async {
    if (!_active || pending.containsKey(platform)) return;
    final attempt = await identity.authorize(token, platform);
    if (!_active) return;
    pending[platform] = attempt;
    status = null;
    errorCode = null;
    errorMessage = null;
    notifyListeners();
    await reopen(attempt);
  }

  static Future<void> _launchBrowser(Uri url) async {
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      throw const Failure('No se pudo abrir el navegador.');
    }
  }

  Future<void> reopen(SocialAuthorization attempt) async {
    if (!_active) return;
    await _openBrowser(attempt.url);
  }

  Future<void> resumePending() async {
    for (final attempt in pending.values.toList()) {
      if (!_active) return;
      try {
        await check(attempt.id);
      } on Object catch (error) {
        if (!_active) return;
        errorMessage = errorText(error);
        if (error is Failure) errorCode = error.code;
        notifyListeners();
      }
    }
  }

  Future<void> check(String id) {
    if (!_active) return Future.value();
    final previous = _checks[id];
    if (previous != null) return previous;
    final work = _check(id).whenComplete(() {
      _checks.remove(id);
    });
    _checks[id] = work;
    return work;
  }

  Future<void> _check(String id) async {
    final expected = pending.entries
        .where((entry) => entry.value.id == id)
        .firstOrNull
        ?.key;
    for (var retry = 0; retry < 3; retry++) {
      if (!_active) return;
      final result = await identity.authorizationStatus(token, id);
      if (!_active) return;
      if (result.id != id ||
          (expected != null &&
              result.platform.toLowerCase() != expected.name)) {
        throw const Failure(
          'El resultado no corresponde al intento de autorización.',
        );
      }
      if (!result.terminal && retry < 2) {
        await _wait(const Duration(milliseconds: 500));
        continue;
      }
      status = switch (result.status) {
        'SUCCEEDED' => 'Cuenta vinculada correctamente.',
        'PENDING' => 'La autorización sigue pendiente. El estado se verifica automáticamente.',
        'EXPIRED' => 'El intento venció. Inicia una nueva autorización.',
        'CANCELLED' ||
        'REJECTED' => 'La autorización fue cancelada o rechazada.',
        _ => 'No se pudo completar la autorización.',
      };
      errorCode = result.errorCode;
      errorMessage = result.errorCode == null
          ? null
          : switch (result.errorCode) {
              'AUTHORIZATION_DENIED' ||
              'SOCIAL_AUTHORIZATION_DENIED' ||
              'ACCESS_DENIED' =>
                'No se concedió el permiso para vincular la cuenta.',
              'SOCIAL_ACCOUNT_ALREADY_LINKED' || 'SOCIAL_ALREADY_LINKED' =>
                'Esta cuenta social ya está vinculada.',
              'PROVIDER_NOT_CONFIGURED' =>
                'El proveedor todavía no está configurado.',
              _ => 'Detalle de autorización: ${result.errorCode}',
            };
      if (result.terminal) {
        pending.removeWhere((_, attempt) => attempt.id == id);
      }
      notifyListeners();
      return;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    pending.clear();
    super.dispose();
  }
}

class SocialScreen extends StatefulWidget {
  const SocialScreen(this.model, {super.key});
  final SocialViewModel model;

  @override
  State<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends State<SocialScreen>
    with FormStateActions<SocialScreen> {
  late Future<List<SocialAccount>> accounts;
  void reload() => setState(() {
    accounts = widget.model.load();
  });
  Future<List<SocialAccount>> checkAccounts() async {
    await widget.model.resumePending();
    return widget.model.load();
  }

  @override
  void initState() {
    super.initState();
    accounts = widget.model.load();
    widget.model.addListener(reload);
  }

  @override
  void dispose() {
    widget.model.removeListener(reload);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Screen(
    'Cuentas sociales',
    children: [
      ...feedback,
      if (widget.model.status != null) Notice(widget.model.status!),
      if (widget.model.errorMessage != null)
        Notice(widget.model.errorMessage!, error: true),
      AsyncContent(
        accounts,
        (items) => [
          if (items.isEmpty) const Notice('Todavía no hay cuentas vinculadas.'),
          for (final account in items)
            Panel(
              account.platform,
              children: [
                if (account.username.isNotEmpty) Text(account.username),
                Text(account.status),
              ],
            ),
        ],
        retry: reload,

        load: checkAccounts,
        autoRefresh: !busy,
      ),
      for (final platform in SocialPlatform.values)
        Panel(
          platform.label,
          children: [
            if (widget.model.pending[platform] case final attempt?) ...[
              ActionButton(
                'Volver al navegador',
                busy ? null : () => run(() => widget.model.reopen(attempt)),
                secondary: true,
              ),
            ] else
              ActionButton(
                'Vincular ${platform.label}',
                busy ? null : () => run(() => widget.model.authorize(platform)),
              ),
          ],
        ),
    ],
  );
}
