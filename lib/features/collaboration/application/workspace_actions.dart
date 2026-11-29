import '../../../core/domain/failure.dart';
import '../domain/workspace.dart';

class WorkspaceActions {
  WorkspaceActions(this.repository);
  final CollaborationRepository repository;

  void validateReference(ContentReference value) {
    if (value.assetId != null) return;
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
    for (final item in content.evidence) {
      validateReference(item);
    }
  }

  void validateDescription(String text) {
    if (text.trim().isEmpty || text.length > 4000) {
      throw const Failure('Completa una descripción de hasta 4000 caracteres.');
    }
  }
}
