import '../../../core/domain/failure.dart';
import '../domain/workspace.dart';

class WorkspaceActions {
  WorkspaceActions(this.repository);
  final CollaborationRepository repository;

  void validateReference(ContentReference value) {
    if ((value.assetId != null) == (value.url != null)) {
      throw const Failure('Usa un enlace o un archivo por referencia.');
    }
    if (value.assetId != null) {
      if (value.assetId!.trim().isEmpty) {
        throw const Failure(
          'Selecciona un archivo o ingresa un enlace de contenido.',
        );
      }
      return;
    }
    final uri = Uri.tryParse(value.url ?? '');
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const Failure('Ingresa un enlace HTTPS válido.');
    }
  }

  void validateContent(DeliveryContent content) {
    validateReference(content.content);
    if (content.notes.length > 4000 ||
        content.evidence.isEmpty ||
        content.evidence.length > 10) {
      throw const Failure(
        'Agrega evidencia y revisa la longitud de la descripción.',
      );
    }
    validateEvidence(content.evidence);
  }

  void validateEvidence(List<ContentReference> evidence) {
    if (evidence.length > 10) {
      throw const Failure('Agrega como máximo 10 evidencias.');
    }
    final seen = <String>{};
    for (final reference in evidence) {
      validateReference(reference);
      if (!seen.add(
        reference.assetId == null
            ? 'url:${reference.url}'
            : 'asset:${reference.assetId}',
      )) {
        throw const Failure('No repitas la misma evidencia.');
      }
    }
  }

  void validateDescription(String text) {
    if (text.trim().isEmpty || text.length > 4000) {
      throw const Failure('Completa una descripción de hasta 4000 caracteres.');
    }
  }
}
