import 'app/connected_workspace.dart';
import 'features/billing/application/paypal_links.dart';
import 'features/billing/presentation/sandbox_screen.dart';

import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:material_ui/material_ui.dart';

import 'app/dependencies.dart';
import 'app/private_shell.dart';
import 'core/presentation/ui.dart';
import 'features/campaign/presentation/campaign_view_model.dart';
import 'features/identity/application/authentication.dart';
import 'features/identity/domain/identity.dart';
import 'features/identity/presentation/auth_screens.dart';
import 'features/identity/presentation/profile_screens.dart';
import 'features/identity/presentation/welcome.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    runApp(CollabPro(Dependencies(), AppLinks()));
  } on Object catch (error) {
    runApp(
      MaterialApp(
        theme: collabTheme(),
        home: Screen(
          'Configuración de CollabPro',
          children: [Notice(errorText(error), error: true)],
        ),
      ),
    );
  }
}

class CollabPro extends StatefulWidget {
  const CollabPro(this.dependencies, this.links, {super.key});
  final Dependencies dependencies;
  final AppLinks links;

  @override
  State<CollabPro> createState() => _CollabProState();
}

class _CollabProState extends State<CollabPro> with WidgetsBindingObserver {
  late final StreamSubscription<Uri> links;
  var navigator = GlobalKey<NavigatorState>();
  String? _navigationScope;
  Session? _active;
  CampaignViewModel? _campaigns;
  SocialViewModel? _social;
  Uri? _deferredSocial;
  Uri? _deferredReset;
  Uri? _deferredBilling;
  bool _handlingBillingReturn = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.dependencies.session.addListener(sessionChanged);
    links = widget.links.uriLinkStream.listen(
      handleLink,
      onError: (Object _) {},
    );
    widget.dependencies.session.restore();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final social = _social;
      if (social != null) unawaited(social.resumePending());
    }
  }

  void sessionChanged() {
    final current = widget.dependencies.session.session;
    if (current?.token != _active?.token ||
        current?.account.id != _active?.account.id) {
      if (_active != null) {
        _deferredSocial = null;
        _deferredBilling = null;
      }
      _campaigns?.dispose();
      _social?.dispose();
      _campaigns = current == null
          ? null
          : widget.dependencies.campaigns(current);
      _social = current == null ? null : widget.dependencies.social(current);
    }
    setState(() => _active = current);
    if (!widget.dependencies.session.restoring) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final reset = _deferredReset;
        if (reset != null) {
          _deferredReset = null;
          handleLink(reset);
        }
        final billing = _deferredBilling;
        if (billing != null && _active != null) {
          _deferredBilling = null;
          handleLink(billing);
        }
        final social = _deferredSocial;
        if (social != null && _social != null) {
          _deferredSocial = null;
          handleLink(social);
        }
      });
    }
  }

  void handleLink(Uri link) {
    final model = widget.dependencies.session;
    final returned = paypalReturn(link);
    if (returned != null) {
      if (_active == null ||
          model.restoring ||
          navigator.currentState == null) {
        _deferredBilling = link;
        return;
      }
      handleBillingReturn(returned);
      return;
    }
    if (link.host == 'password-reset' && link.scheme == 'collabpro') {
      final nav = navigator.currentState;
      if (nav == null || model.restoring) {
        _deferredReset = link;
        return;
      }
      final token = passwordResetToken(link);
      openPage(
        nav.context,
        token == null
            ? const Screen(
                'Enlace inválido',
                children: [
                  Notice(
                    'Solicita un nuevo enlace de recuperación.',
                    error: true,
                  ),
                ],
              )
            : AuthScreen(model, AuthForm.reset, token: token),
      );
      return;
    }
    if (!isCollabProLink(link, 'social-authorization-completed')) return;
    final parameters = link.queryParametersAll;
    final values = parameters['authorizationId'];
    if (parameters.length != 1 || values == null || values.length != 1) return;
    final id = values.single;
    if (!RegExp(
      r'^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}$',
    ).hasMatch(id)) {
      return;
    }
    if (_active == null) {
      _deferredSocial = link;
      return;
    }
    if (_active!.account.isBrand) return;
    final nav = navigator.currentState;
    final social = _social!;
    if (nav == null) return;
    openPage(nav.context, SocialScreen(social));
    unawaited(
      social.check(id).catchError((Object error) {
        if (nav.mounted) notify(nav.context, errorText(error));
      }),
    );
  }

  Future<void> handleBillingReturn(PayPalReturn returned) async {
    if (_handlingBillingReturn) return;
    final owner = _active;
    if (owner == null) return;
    _handlingBillingReturn = true;
    final generation = widget.dependencies.session.generation;
    try {
      final commands = widget.dependencies.billingCommands(owner);
      final result = await commands.checkBrowserReturn(returned);
      if (result == null ||
          !mounted ||
          widget.dependencies.session.generation != generation ||
          navigator.currentState == null) {
        return;
      }
      final connected = ConnectedWorkspace(widget.dependencies, owner);
      openPage(
        navigator.currentState!.context,
        returned.host == 'compensation-return'
            ? CompensationScreen(commands, returned.id, owner.account.isBrand)
            : connected.billingScreen(
                authorization: returned.host == 'billing-return'
                    ? returned.id
                    : null,
                subscription: returned.host == 'subscription-return'
                    ? returned.id
                    : null,
              ),
      );
    } on Object catch (error) {
      if (mounted &&
          widget.dependencies.session.generation == generation &&
          navigator.currentContext != null) {
        notify(navigator.currentContext!, errorText(error));
      }
    } finally {
      _handlingBillingReturn = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    links.cancel();
    widget.dependencies.session.removeListener(sessionChanged);
    _campaigns?.dispose();
    _social?.dispose();
    widget.dependencies.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final deps = widget.dependencies;
    final model = deps.session;
    final mode = model.restoring
        ? 'restoring'
        : model.verificationError != null
        ? 'verification'
        : _active == null
        ? 'public'
        : 'private';
    final key = ValueKey('$mode-${_active?.account.id}-${_active?.expiresAt}');
    if (_navigationScope != key.value) {
      _navigationScope = key.value;
      navigator = GlobalKey<NavigatorState>();
    }
    return KeyedSubtree(
      key: key,
      child: MaterialApp(
        title: 'CollabPro',
        debugShowCheckedModeBanner: false,
        navigatorKey: navigator,
        theme: collabTheme(),
        home: switch (mode) {
          'restoring' => const Screen(
            'Verificando sesión',
            children: [LinearProgressIndicator()],
          ),
          'verification' => Screen(
            'Verificar sesión',
            children: [
              Notice(
                errorText(model.verificationError!),
                error: true,
                retry: model.restore,
              ),
              ActionButton('Cerrar sesión', () async {
                try {
                  await model.signOut();
                } on Object catch (error) {
                  if (navigator.currentContext case final context?
                      when context.mounted) {
                    notify(context, errorText(error));
                  }
                }
              }, secondary: true),
            ],
          ),
          'private' => PrivateShell(deps, _campaigns!, _social!),
          _ => Welcome(model),
        },
      ),
    );
  }
}
