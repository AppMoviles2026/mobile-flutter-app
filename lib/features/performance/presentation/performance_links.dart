import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/domain/failure.dart';
import '../application/performance_inputs.dart';

bool get nativeSharing =>
    !kIsWeb &&
    [
      TargetPlatform.android,
      TargetPlatform.iOS,
    ].contains(defaultTargetPlatform);
Future<void> sharePerformance(String text) async {
  if (text.isEmpty || text.length > 2048) {
    throw const Failure('El mecanismo no contiene un enlace o código válido.');
  }
  if (nativeSharing) {
    await const MethodChannel('collabpro/sharing')
        .invokeMethod<void>('share', {'text': text});
  } else {
    await Clipboard.setData(ClipboardData(text: text));
  }
}

Future<void> openTrackingLink(String text) async {
  final uri = PerformanceInputs.tracking(text);
  if (uri == null) {
    throw const Failure('El enlace público de atribución no es válido.');
  }
  if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
    throw const Failure('No se pudo abrir el enlace público.');
  }
}
