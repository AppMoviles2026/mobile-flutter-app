import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;

import 'automatic_refresh.dart';

import '../domain/failure.dart';

const teal = Color(0xff087e80);
const ink = Color(0xff172b39);
const muted = Color(0xff5e7280);
const canvas = Color(0xfff6f8f7);
const lightTeal = Color(0xffe1f4f1);
const border = Color(0xffdce6e4);

ThemeData collabTheme() {
  final colors = ColorScheme.fromSeed(seedColor: teal).copyWith(
    primary: teal,
    onPrimary: Colors.white,
    secondaryContainer: lightTeal,
    surface: canvas,
    onSurface: ink,
    outline: border,
  );
  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: canvas,
    appBarTheme: const AppBarTheme(
      backgroundColor: canvas,
      foregroundColor: ink,
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: lightTeal,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}

void openPage(BuildContext context, Widget page) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
}

String errorText(Object error) => error is Failure
    ? error.toString()
    : 'No se pudo completar la operación. Inténtalo de nuevo.';

void notify(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

String displayDate(DateTime? value) {
  if (value == null) return 'Sin fecha';
  final local = value.toLocal();
  String pad(int n) => n.toString().padLeft(2, '0');
  return '${local.year}-${pad(local.month)}-${pad(local.day)} ${pad(local.hour)}:${pad(local.minute)}';
}

class Screen extends StatelessWidget {
  const Screen(
    this.title, {
    super.key,
    this.subtitle,
    required this.children,
    this.embedded = false,
    this.trailing,
  });
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final bool embedded;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final content = SafeArea(
      top: !embedded,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        height: 1.12,
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    subtitle!,
                    style: const TextStyle(
                      fontSize: 16,
                      color: muted,
                      height: 1.4,
                    ),
                  ),
                ),
              const SizedBox(height: 22),
              for (final child in children)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: child,
                ),
            ],
          ),
        ),
      ),
    );
    return embedded
        ? content
        : Scaffold(
            appBar: AppBar(
              title: const Text(
                'CollabPro',
                style: TextStyle(fontWeight: FontWeight.w800, color: teal),
              ),
            ),
            body: content,
          );
  }
}

class Panel extends StatelessWidget {
  const Panel(
    this.title, {
    super.key,
    required this.children,
    this.tint = false,
    this.onTap,
    this.icon,
  });
  final String title;
  final List<Widget> children;
  final bool tint;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Material(
    color: tint ? lightTeal : Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: border),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, color: teal),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (onTap != null) const Icon(Icons.chevron_right, color: teal),
              ],
            ),
            for (final child in children)
              Padding(padding: const EdgeInsets.only(top: 8), child: child),
          ],
        ),
      ),
    ),
  );
}

class ActionButton extends StatelessWidget {
  const ActionButton(
    this.label,
    this.onPressed, {
    super.key,
    this.secondary = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool secondary;

  @override
  Widget build(BuildContext context) => secondary
      ? OutlinedButton(onPressed: onPressed, child: Text(label))
      : FilledButton(onPressed: onPressed, child: Text(label));
}

class Entry extends StatelessWidget {
  const Entry(
    this.label,
    this.controller, {
    super.key,
    this.secret = false,
    this.lines = 1,
    this.type,
    this.enabled = true,
    this.hint,
  });
  final String label;
  final TextEditingController controller;
  final bool secret, enabled;
  final int lines;
  final TextInputType? type;
  final String? hint;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    obscureText: secret,
    maxLines: lines,
    keyboardType: type,
    enabled: enabled,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      alignLabelWithHint: lines > 1,
    ),
  );
}

class Notice extends StatelessWidget {
  const Notice(this.message, {super.key, this.retry, this.error = false});
  final String message;
  final VoidCallback? retry;
  final bool error;

  @override
  Widget build(BuildContext context) => Card(
    color: error ? Theme.of(context).colorScheme.errorContainer : lightTeal,
    elevation: 0,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message),
          if (retry != null)
            TextButton(onPressed: retry, child: const Text('Reintentar')),
        ],
      ),
    ),
  );
}

class AsyncContent<T> extends StatefulWidget {
  const AsyncContent(
    this.future,
    this.builder, {
    super.key,
    this.retry,
    this.load,
    this.autoRefresh = true,
  });
  final Future<T> future;
  final List<Widget> Function(T) builder;
  final VoidCallback? retry;
  final Future<T> Function()? load;
  final bool autoRefresh;

  @override
  State<AsyncContent<T>> createState() => _AsyncContentState<T>();
}

class _AsyncContentState<T> extends State<AsyncContent<T>>
    with AutomaticRefresh<AsyncContent<T>> {
  late Future<T> current = track(widget.future);
  bool completed = false;
  int revision = 0;
  Object? refreshFailure;

  Future<T> track(Future<T> future) async {
    final request = revision;
    try {
      return await future;
    } finally {
      if (mounted && request == revision) completed = true;
    }
  }

  @override
  bool get automaticRefreshAvailable => widget.load != null;
  @override
  bool get automaticRefreshEnabled => widget.autoRefresh && completed;

  @override
  void didUpdateWidget(covariant AsyncContent<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.future != oldWidget.future) {
      revision++;
      completed = false;
      refreshFailure = null;
      current = track(widget.future);
    }
  }

  @override
  Future<void> refreshAutomatically() async {
    final request = revision;
    final generation = refreshGeneration;
    final T value;
    try {
      value = await widget.load!();
    } on Object {
      if (request != revision ||
          generation != refreshGeneration ||
          !widget.autoRefresh) {
        return;
      }
      rethrow;
    }
    if (!automaticRefreshVisible ||
        !widget.autoRefresh ||
        request != revision ||
        generation != refreshGeneration) {
      return;
    }
    setState(() {
      refreshFailure = null;
      current = SynchronousFuture(value);
    });
  }

  @override
  void automaticRefreshFailed(Object failure) {
    setState(() => refreshFailure = failure);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: current,
    builder: (_, state) {
      if (state.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator();
      }
      if (state.hasError) {
        return Notice(
          errorText(state.error!),
          retry: widget.retry,
          error: true,
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (refreshFailure != null)
            Notice(errorText(refreshFailure!), error: true),
          for (final child in widget.builder(state.data as T))
            Padding(padding: const EdgeInsets.only(bottom: 10), child: child),
        ],
      );
    },
  );
}

mixin FormStateActions<T extends StatefulWidget> on State<T> {
  bool busy = false;
  String? error;
  Future<void> run(Future<void> Function() work) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await work();
    } on Object catch (failure) {
      if (mounted) setState(() => error = errorText(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<Widget> get feedback => [
    if (busy) const LinearProgressIndicator(),
    if (error != null) Notice(error!, error: true),
  ];
}
