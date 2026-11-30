import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../domain/failure.dart';
import '../domain/private_asset.dart';
import 'ui.dart';
import '../application/operation_draft.dart';

class AssetPicker extends StatefulWidget {
  const AssetPicker(
    this.repository,
    this.path,
    this.onChanged, {
    super.key,
    this.onBusy,
    this.selection,
    this.isActive,
  });
  final PrivateAssetRepository repository;
  final String path;
  final ValueChanged<List<PrivateAsset>> onChanged;
  final ValueChanged<bool>? onBusy;
  final AttachmentSelection? selection;
  final bool Function()? isActive;
  @override
  State<AssetPicker> createState() => _AssetPickerState();
}

class _AssetPickerState extends State<AssetPicker>
    with FormStateActions<AssetPicker> {
  late final selection = widget.selection ?? AttachmentSelection();
  List<PrivateAsset> get assets => selection.assets;
  PrivateDocument? get pending => selection.pending;
  set pending(PrivateDocument? value) => selection.pending = value;
  String? get request => selection.requestId;
  set request(String? value) => selection.requestId = value;
  bool get active => widget.isActive?.call() ?? mounted;
  @override
  void initState() {
    super.initState();
    if (selection.running != null) {
      Future.microtask(() {
        if (mounted) track(() => run(upload));
      });
    }
  }

  Future<void> track(Future<void> Function() operation) async {
    widget.onBusy?.call(true);
    try {
      await operation();
    } finally {
      if (mounted) widget.onBusy?.call(false);
    }
  }

  Future<void> select() => track(
    () => run(() async {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Imágenes, PDF y video MP4',
            extensions: ['jpg', 'jpeg', 'png', 'pdf', 'webp', 'mp4'],
            mimeTypes: [
              'image/jpeg',
              'image/png',
              'application/pdf',
              'image/webp',
              'video/mp4',
            ],
            uniformTypeIdentifiers: [
              'public.jpeg',
              'public.png',
              'com.adobe.pdf',
              'org.webmproject.webp',
              'public.mpeg-4',
            ],
          ),
        ],
      );
      if (file == null || !active) return;
      if (await file.length() > 10 * 1024 * 1024) {
        throw const Failure('Adjunta un archivo de hasta 10 MB.');
      }
      final extension = file.name.split('.').last.toLowerCase();
      final mime = {
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'png': 'image/png',
        'pdf': 'application/pdf',
        'webp': 'image/webp',
        'mp4': 'video/mp4',
      }[extension];
      if (mime == null) {
        throw const Failure('Elige PDF, JPEG, PNG, WebP o MP4.');
      }
      final bytes = await file.readAsBytes();
      if (!active) return;
      pending = PrivateDocument(file.name, mime, bytes);
      request = const Uuid().v4();
      await upload();
    }),
  );
  Future<void> upload() async {
    if (!active) return;
    final running = selection.running;
    if (running != null) {
      await running;
    } else {
      final task = uploadPending();
      selection.running = task;
      try {
        await task;
      } on Failure catch (error) {
        if (!error.uncertain &&
            (error.status == null ||
                (error.status! < 500 && ![408, 429].contains(error.status)))) {
          pending = null;
          request = null;
        }
        rethrow;
      } finally {
        selection.running = null;
      }
    }
    if (mounted) {
      setState(() {});
      widget.onChanged(List.unmodifiable(assets));
    }
  }

  Future<void> uploadPending() async {
    final asset = await widget.repository.upload(
      widget.path,
      pending!,
      request!,
    );
    if (!active) return;
    if (!assets.any((existing) => existing.id == asset.id)) assets.add(asset);
    pending = null;
    request = null;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ...feedback,
      for (final asset in assets)
        ListTile(
          title: Text(asset.name),
          subtitle: Text('${asset.size} bytes'),
          trailing: IconButton(
            tooltip: 'Quitar adjunto',
            onPressed: busy
                ? null
                : () {
                    setState(() => assets.remove(asset));
                    widget.onChanged(List.unmodifiable(assets));
                  },
            icon: const Icon(Icons.close),
          ),
        ),
      if (pending != null)
        ActionButton(
          'Reintentar carga de ${pending!.name}',
          busy ? null : () => track(() => run(upload)),
          secondary: true,
        ),
      ActionButton(
        'Adjuntar archivo',
        busy || assets.length >= 10 || pending != null ? null : select,
        secondary: true,
      ),
    ],
  );
}

Future<bool> savePrivateAsset(
  PrivateAssetRepository repository,
  String prefix,
  String id,
) async {
  final asset = await repository.details(prefix, id);
  final name = asset.name.replaceAll(RegExp(r'[^a-zA-Z0-9._ -]'), '_');
  if (!kIsWeb &&
      [
        TargetPlatform.android,
        TargetPlatform.iOS,
      ].contains(defaultTargetPlatform)) {
    final document = await repository.download(prefix, asset);
    return await const MethodChannel('collabpro/private_files')
            .invokeMethod<bool>('save', {
              'name': name,
              'mediaType': asset.mediaType,
              'bytes': document.bytes,
            }) ??
        false;
  }
  final location = await getSaveLocation(suggestedName: name);
  if (location == null) return false;
  final document = await repository.download(prefix, asset);
  await XFile.fromData(
    document.bytes,
    mimeType: document.mediaType,
    name: name,
  ).saveTo(location.path);
  return true;
}

Future<void> openEvidenceLink(String value) async {
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    throw const Failure('El enlace debe ser HTTPS y no incluir credenciales.');
  }
  if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
    throw const Failure('No se pudo abrir el enlace.');
  }
}

class AssetReference extends StatefulWidget {
  const AssetReference(
    this.repository,
    this.prefix, {
    super.key,
    this.url,
    this.id,
  });
  final PrivateAssetRepository? repository;
  final String prefix;
  final String? url, id;
  @override
  State<AssetReference> createState() => _AssetReferenceState();
}

class _AssetReferenceState extends State<AssetReference>
    with FormStateActions<AssetReference> {
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ...feedback,
      if (widget.url != null) ...[
        SelectableText(widget.url!),
        ActionButton(
          'Abrir enlace',
          busy ? null : () => run(() => openEvidenceLink(widget.url!)),
          secondary: true,
        ),
      ] else if (widget.repository != null && widget.id != null)
        ActionButton(
          'Guardar archivo adjunto',
          busy
              ? null
              : () => run(() async {
                  final saved = await savePrivateAsset(
                    widget.repository!,
                    widget.prefix,
                    widget.id!,
                  );
                  if (context.mounted && saved) {
                    notify(
                      context,
                      'Archivo guardado en el destino seleccionado.',
                    );
                  }
                }),
          secondary: true,
        ),
    ],
  );
}
