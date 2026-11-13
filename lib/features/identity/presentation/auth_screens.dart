import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/ui.dart';
import '../domain/identity.dart';
import 'session_view_model.dart';

enum AuthForm { login, register, recover, reset }

class AuthScreen extends StatefulWidget {
  const AuthScreen(this.model, this.form, {super.key, this.type, this.token});
  final SessionViewModel model;
  final AuthForm form;
  final AccountType? type;
  final String? token;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen>
    with FormStateActions<AuthScreen> {
  final email = TextEditingController();
  final name = TextEditingController();
  final password = TextEditingController();
  final confirmation = TextEditingController();
  String? message;

  @override
  void dispose() {
    for (final controller in [email, name, password, confirmation]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> submit() => run(() async {
    final auth = widget.model.authentication;
    switch (widget.form) {
      case AuthForm.login:
        await widget.model.signIn(email.text, password.text);
      case AuthForm.register:
        await auth.register(widget.type!, name.text, email.text, password.text);
        if (mounted) {
          notify(context, 'Cuenta creada. Ya puedes iniciar sesión.');
          Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) => AuthScreen(widget.model, AuthForm.login),
            ),
          );
        }
      case AuthForm.recover:
        final response = await auth.recover(email.text);
        if (mounted) setState(() => message = response);
      case AuthForm.reset:
        await auth.reset(widget.token!, password.text, confirmation.text);
        if (mounted) setState(() => message = 'Contraseña actualizada.');
    }
  });

  @override
  Widget build(BuildContext context) {
    final form = widget.form;
    final brand = widget.type == AccountType.brand;
    final title = switch (form) {
      AuthForm.login => 'Iniciar sesión',
      AuthForm.register =>
        brand ? 'Registro de empresa' : 'Registro de creador',
      AuthForm.recover => 'Recuperar contraseña',
      AuthForm.reset => 'Nueva contraseña',
    };
    final reset = form == AuthForm.reset;
    return Screen(
      title,
      children: [
        if (message != null) Notice(message!),
        ...feedback,
        if (form == AuthForm.register)
          Entry(
            brand ? 'Nombre comercial' : 'Nombre público',
            name,
            enabled: !busy,
          ),
        if (!reset)
          Entry(
            'Correo electrónico',
            email,
            type: TextInputType.emailAddress,
            enabled: !busy,
          ),
        if (form != AuthForm.recover && (!reset || message == null))
          Entry('Contraseña', password, secret: true, enabled: !busy),
        if (reset && message == null)
          Entry(
            'Confirmar contraseña',
            confirmation,
            secret: true,
            enabled: !busy,
          ),
        if (!reset || message == null)
          ActionButton(switch (form) {
            AuthForm.login => 'Ingresar',
            AuthForm.register => 'Crear cuenta',
            AuthForm.recover => 'Enviar instrucciones',
            AuthForm.reset => 'Cambiar contraseña',
          }, busy ? null : submit),
        if (form == AuthForm.login) ...[
          ActionButton(
            'Olvidé mi contraseña',
            busy
                ? null
                : () => openPage(
                    context,
                    AuthScreen(widget.model, AuthForm.recover),
                  ),
            secondary: true,
          ),
          ActionButton(
            'Crear cuenta',
            busy
                ? null
                : () => openPage(context, RolePicker(widget.model, false)),
            secondary: true,
          ),
        ],
        if (form == AuthForm.register ||
            form == AuthForm.recover ||
            (reset && message != null))
          ActionButton(
            'Ir al inicio de sesión',
            busy
                ? null
                : () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(
                      builder: (_) => AuthScreen(widget.model, AuthForm.login),
                    ),
                  ),
            secondary: true,
          ),
      ],
    );
  }
}

class RolePicker extends StatelessWidget {
  const RolePicker(this.model, this.english, {super.key});
  final SessionViewModel model;
  final bool english;

  @override
  Widget build(BuildContext context) => Screen(
    english ? 'How will you use CollabPro?' : '¿Cómo usarás CollabPro?',
    subtitle: english
        ? 'Choose your account type to continue.'
        : 'Elige tu tipo de cuenta para continuar.',
    children: [
      Panel(
        english ? 'I represent a business' : 'Represento una empresa',
        icon: Icons.business_outlined,
        onTap: () => openPage(
          context,
          AuthScreen(model, AuthForm.register, type: AccountType.brand),
        ),
        children: [
          Text(
            english
                ? 'Create campaigns and work with creators.'
                : 'Crea campañas y trabaja con creadores.',
          ),
        ],
      ),
      Panel(
        english ? 'I’m a creator' : 'Soy creador',
        icon: Icons.person_outline,
        onTap: () => openPage(
          context,
          AuthScreen(model, AuthForm.register, type: AccountType.creator),
        ),
        children: [
          Text(
            english
                ? 'Discover campaigns and work with brands.'
                : 'Descubre campañas y colabora con marcas.',
          ),
        ],
      ),
    ],
  );
}
