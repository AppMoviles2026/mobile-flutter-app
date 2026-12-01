import 'package:material_ui/material_ui.dart';

import '../../../core/domain/failure.dart';
import '../../../core/presentation/ui.dart';
import '../../../core/presentation/automatic_refresh.dart';
import '../application/manage_business_profile.dart';
import '../domain/business_profile.dart';

class BusinessProfileScreen extends StatefulWidget {
  const BusinessProfileScreen(this.useCase, this.onSaved, {super.key});
  final ManageBusinessProfile useCase;
  final Future<void> Function() onSaved;
  @override
  State<BusinessProfileScreen> createState() => _BusinessProfileScreenState();
}

class _BusinessProfileScreenState extends State<BusinessProfileScreen>
    with
        FormStateActions<BusinessProfileScreen>,
        AutomaticRefresh<BusinessProfileScreen> {
  final name = TextEditingController();
  final description = TextEditingController();
  final category = TextEditingController();
  final location = TextEditingController();
  BusinessProfile? profile, latest;
  bool get dirty =>
      profile != null &&
      (name.text != profile!.name ||
          description.text != profile!.description ||
          category.text != profile!.category ||
          location.text != profile!.location);
  @override
  bool get automaticRefreshEnabled => !busy && !dirty && latest == null;
  @override
  Future<void> refreshAutomatically() async {
    final generation = refreshGeneration;
    final value = await widget.useCase.load();
    if (automaticRefreshVisible &&
        generation == refreshGeneration &&
        !busy &&
        !dirty &&
        latest == null) {
      setState(() {
        fill(value);
        error = null;
      });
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

  void fill(BusinessProfile value) {
    profile = value;
    latest = null;
    name.text = value.name;
    description.text = value.description;
    category.text = value.category;
    location.text = value.location;
  }

  Future<void> load() => run(() async {
    final value = await widget.useCase.load();
    if (mounted) setState(() => fill(value));
  });

  Future<void> save() => run(() async {
    try {
      final value = await widget.useCase.save(
        BusinessProfile(
          profile!.id,
          name.text,
          description.text,
          category.text,
          location.text,
          profile!.version,
        ),
      );
      if (!mounted) return;
      setState(() => fill(value));
      notify(context, 'Perfil empresarial actualizado.');
      await widget.onSaved();
    } on Failure catch (failure) {
      if (failure.status == 409) {
        final value = await widget.useCase.load();
        if (mounted) setState(() => latest = value);
      }
      rethrow;
    }
  });

  @override
  void dispose() {
    for (final field in [name, description, category, location]) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Screen(
    'Perfil de empresa',
    children: [
      ...feedback,
      if (profile != null) ...[
        Entry('Nombre comercial', name, enabled: !busy),
        Entry('Descripción', description, lines: 4, enabled: !busy),
        Entry('Rubro', category, enabled: !busy),
        Entry('Ubicación', location, enabled: !busy),
        if (latest case final saved?)
          Panel(
            'Hay cambios guardados recientemente',
            children: [
              Text(saved.name),
              Text(saved.description),
              Text(saved.category),
              Text(saved.location),
              ActionButton(
                'Usar versión guardada',
                busy ? null : () => setState(() => fill(saved)),
                secondary: true,
              ),
              ActionButton(
                'Reaplicar mis ediciones',
                busy
                    ? null
                    : () => setState(() {
                        profile = saved;
                        latest = null;
                        error = null;
                      }),
                secondary: true,
              ),
            ],
          ),
        ActionButton('Guardar perfil', busy || latest != null ? null : save),
      ],
      if (profile == null)
        ActionButton('Reintentar carga', busy ? null : load, secondary: true),
    ],
  );
}
