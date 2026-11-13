import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/ui.dart';
import '../domain/identity.dart';
import 'auth_screens.dart';
import 'session_view_model.dart';

class Welcome extends StatefulWidget {
  const Welcome(this.model, {super.key});
  final SessionViewModel model;

  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
  bool english = false;

  @override
  Widget build(BuildContext context) => Screen(
    english
        ? 'Connect brands with real talent'
        : 'Conecta marcas con talento real',
    subtitle: english
        ? 'Clear campaigns, relevant creators and visible results in one place.'
        : 'Campañas claras, creadores afines y resultados visibles en un solo lugar.',
    trailing: SegmentedButton<bool>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: false, label: Text('ES')),
        ButtonSegment(value: true, label: Text('EN')),
      ],
      selected: {english},
      onSelectionChanged: (values) => setState(() => english = values.single),
    ),
    children: [
      if (widget.model.notice != null) Notice(widget.model.notice!),
      Panel(
        english ? 'I’m a business' : 'Soy una empresa',
        tint: true,
        icon: Icons.business_outlined,
        children: [
          Text(
            english
                ? 'Find creators for your audience and manage campaigns with confidence.'
                : 'Encuentra creadores para tu audiencia y gestiona tus campañas con confianza.',
          ),
          ActionButton(
            english ? 'Explore for businesses' : 'Descubrir para empresas',
            () => openPage(context, About(widget.model, true, english)),
          ),
        ],
      ),
      Panel(
        english ? 'I’m a creator' : 'Soy creador de contenido',
        icon: Icons.person_outline,
        children: [
          Text(
            english ? 'Discover campaigns and review terms before applying.' : 'Descubre campañas y conoce las condiciones antes de postular.',
          ),
          ActionButton(
            english ? 'Explore for creators' : 'Descubrir para creadores',
            () => openPage(context, About(widget.model, false, english)),
            secondary: true,
          ),
        ],
      ),
      ActionButton(
        english ? 'Create account' : 'Crear cuenta',
        () => openPage(context, RolePicker(widget.model, english)),
      ),
      ActionButton(
        english ? 'Sign in' : 'Ya tengo cuenta',
        () => openPage(context, AuthScreen(widget.model, AuthForm.login)),
        secondary: true,
      ),
      TextButton(
        onPressed: () => openPage(context, Contact(english)),
        child: Text(
          english
              ? 'Questions? Contact us →'
              : '¿Tienes preguntas? Contáctanos →',
        ),
      ),
    ],
  );
}

class About extends StatelessWidget {
  const About(
    this.model,
    this.brand,
    this.english, {
    super.key,
    this.steps = false,
  });
  final SessionViewModel model;
  final bool brand, english, steps;

  @override
  Widget build(BuildContext context) {
    final actions = english
        ? (brand
              ? [
                  'Define campaigns and deliverables',
                  'Review applications',
                  'Confirm agreements',
                  'Validate content and compensation',
                ]
              : [
                  'Find campaigns by niche',
                  'Review requirements and terms',
                  'Confirm agreements',
                  'Submit evidence and track payments',
                ])
        : (brand
              ? [
                  'Define campañas y entregables',
                  'Revisa postulaciones',
                  'Formaliza el acuerdo',
                  'Valida contenido y compensaciones',
                ]
              : [
                  'Encuentra campañas por nicho',
                  'Revisa requisitos y condiciones',
                  'Confirma el acuerdo',
                  'Entrega evidencias y sigue tu pago',
                ]);
    return Screen(
      steps
          ? (english ? 'How it works' : 'Así funciona')
          : (english
                ? (brand
                      ? 'More control for your brand'
                      : 'More opportunities for your content')
                : (brand
                      ? 'Más control para tu marca'
                      : 'Más oportunidades para tu contenido')),
      children: [
        if (steps)
          ...actions.map(
            (action) => Panel(
              action,
              icon: Icons.check_circle_outline,
              children: const [],
            ),
          )
        else
          Panel(
            english ? 'What you can do' : 'Lo que puedes hacer',
            children: actions.map(Text.new).toList(),
          ),
        if (!steps)
          ActionButton(
            english ? 'How it works' : 'Cómo funciona',
            () => openPage(context, About(model, brand, english, steps: true)),
          ),
        ActionButton(
          english ? 'Create my account' : 'Crear mi cuenta',
          () => openPage(
            context,
            AuthScreen(
              model,
              AuthForm.register,
              type: brand ? AccountType.brand : AccountType.creator,
            ),
          ),
          secondary: !steps,
        ),
      ],
    );
  }
}

class Contact extends StatefulWidget {
  const Contact(this.english, {super.key});
  final bool english;

  @override
  State<Contact> createState() => _ContactState();
}

class _ContactState extends State<Contact> {
  final name = TextEditingController();
  final email = TextEditingController();
  final message = TextEditingController();
  bool? valid;

  @override
  void dispose() {
    for (final controller in [name, email, message]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final en = widget.english;
    return Screen(
      en ? 'Let’s talk' : 'Hablemos',
      children: [
        Entry(en ? 'Name' : 'Nombre', name),
        Entry(
          en ? 'Email' : 'Correo electrónico',
          email,
          type: TextInputType.emailAddress,
        ),
        Entry(en ? 'Message' : 'Consulta', message, lines: 4),
        if (valid == true)
          Notice(
            en
                ? 'Preview. Your message is ready.'
                : 'Vista previa. Tu consulta está lista.',
          ),
        if (valid == false)
          Notice(
            en
                ? 'Enter your name, a valid email and a message.'
                : 'Completa el nombre, un correo válido y tu consulta.',
            error: true,
          ),
        ActionButton(
          en ? 'Send message' : 'Enviar consulta',
          () => setState(
            () => valid =
                name.text.trim().isNotEmpty &&
                email.text.contains('@') &&
                message.text.trim().isNotEmpty,
          ),
        ),
      ],
    );
  }
}
