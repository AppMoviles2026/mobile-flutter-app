import 'dart:typed_data';

class PrivateDocument {
  const PrivateDocument(this.name, this.mediaType, this.bytes);
  final String name, mediaType;
  final Uint8List bytes;
}

class PrivateAsset {
  const PrivateAsset(this.id, this.name, this.mediaType, this.size);
  final String id, name, mediaType;
  final int size;
}

abstract interface class PrivateAssetRepository {
  Future<PrivateAsset> upload(
    String path,
    PrivateDocument document,
    String requestId,
  );
  Future<PrivateDocument> download(String prefix, PrivateAsset asset);
  Future<PrivateAsset> details(String prefix, String id);
}
