import 'package:material_ui/material_ui.dart';

import 'ui.dart';

class PreviewScreen extends StatelessWidget {
  const PreviewScreen(
    this.title, {
    super.key,
    required this.children,
    this.embedded = false,
  });
  final String title;
  final List<Widget> children;
  final bool embedded;

  @override
  Widget build(BuildContext context) => Screen(
    title,
    embedded: embedded,
    children: [const Notice('Prototipo · Datos de ejemplo'), ...children],
  );
}

class PreviewStates extends StatefulWidget {
  const PreviewStates(
    this.title,
    this.initial,
    this.options, {
    super.key,
    this.details = const [],
  });
  final String title, initial;
  final Map<String, String> options;
  final List<Widget> details;

  @override
  State<PreviewStates> createState() => _PreviewStatesState();
}

class _PreviewStatesState extends State<PreviewStates> {
  late String status = widget.initial;

  @override
  Widget build(BuildContext context) => PreviewScreen(
    widget.title,
    children: [
      ...widget.details,
      Panel('Estado', tint: true, children: [Text(status)]),
      for (final option in widget.options.entries)
        ActionButton(
          option.key,
          () => setState(() => status = option.value),
          secondary: true,
        ),
    ],
  );
}
