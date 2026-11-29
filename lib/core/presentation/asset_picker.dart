import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../domain/failure.dart';
import '../domain/private_asset.dart';
import 'ui.dart';

class AssetPicker extends StatefulWidget {
  const AssetPicker(
    this.repository,
    this.path,
    this.onChanged, {
    super.key,
    this.onBusy,
  });
  final PrivateAssetRepository repository;
  final String path;
  final ValueChanged<List<PrivateAsset>> onChanged;
  final ValueChanged<bool>? onBusy;
  @override
  State<AssetPicker> createState() => _AssetPickerState();
}

class _AssetPickerState extends State<AssetPicker>
    with FormStateActions<AssetPicker> {
  final assets = <PrivateAsset>[];
  PrivateDocument? pending;
  String? request;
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
            label: 'Imágenes y PDF',
            extensions: ['jpg', 'jpeg', 'png', 'pdf'],
            mimeTypes: ['image/jpeg', 'image/png', 'application/pdf'],
            uniformTypeIdentifiers: [
              'public.jpeg',
              'public.png',
              'com.adobe.pdf',
            ],
          ),
        ],
      );
      if (file == null) return;
      if (await file.length() > 10 * 1024 * 1024) {
        throw const Failure('Adjunta un archivo de hasta 10 MB.');
      }
      final extension = file.name.split('.').last.toLowerCase();
      final mime = {
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'png': 'image/png',
        'pdf': 'application/pdf',
      }[extension];
      if (mime == null) throw const Failure('Elige un archivo JPG, PNG o PDF.');
      pending = PrivateDocument(file.name, mime, await file.readAsBytes());
      request = const Uuid().v4();
      await upload();
    }),
  );
  Future<void> upload() async {
    final asset = await widget.repository.upload(
      widget.path,
      pending!,
      request!,
    );
    if (!mounted) return;
    setState(() {
      assets.add(asset);
      pending = null;
      request = null;
    });
    widget.onChanged(List.unmodifiable(assets));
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

Future<void> savePrivateAsset(
  PrivateAssetRepository repository,
  String prefix,
  String id,
) async {
  final asset = await repository.details(prefix, id);
  if (!kIsWeb &&
      [
        TargetPlatform.iOS,
        TargetPlatform.android,
      ].contains(defaultTargetPlatform)) {
    final directory = await getApplicationDocumentsDirectory();
    final document = await repository.download(prefix, asset);
    final safeName = document.name.replaceAll(RegExp(r'[^a-zA-Z0-9._ -]'), '_');
    await XFile.fromData(
      document.bytes,
      mimeType: document.mediaType,
      name: safeName,
    ).saveTo('${directory.path}/${asset.id}_$safeName');
    return;
  }
  final location = await getSaveLocation(suggestedName: asset.name);
  if (location == null) return;
  final document = await repository.download(prefix, asset);
  await XFile.fromData(
    document.bytes,
    mimeType: document.mediaType,
    name: document.name,
  ).saveTo(location.path);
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
      if (widget.url != null)
        SelectableText(widget.url!)
      else if (widget.repository != null && widget.id != null)
        ActionButton(
          'Guardar archivo adjunto',
          busy
              ? null
              : () => run(() async {
                  await savePrivateAsset(
                    widget.repository!,
                    widget.prefix,
                    widget.id!,
                  );
                  if (context.mounted) {
                    notify(
                      context,
                      'Archivo guardado en Documentos de CollabPro.',
                    );
                  }
                }),
          secondary: true,
        ),
    ],
  );
}
