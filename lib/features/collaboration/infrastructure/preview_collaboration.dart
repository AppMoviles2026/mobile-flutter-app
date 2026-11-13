import '../domain/collaboration.dart';

class PreviewCollaboration implements CollaborationRepository {
  const PreviewCollaboration();
  @override
  Collaboration active() => const Collaboration(
    'Sabores que conectan',
    'Maki House × Camila Rojas',
    'En ejecución',
    '18 oct 2026',
  );
}
