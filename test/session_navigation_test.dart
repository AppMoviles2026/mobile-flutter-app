import 'package:app_links/app_links.dart';
import 'package:collabpro/app/dependencies.dart';
import 'package:collabpro/core/domain/failure.dart';
import 'package:collabpro/features/identity/application/authentication.dart';
import 'package:collabpro/main.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

Dependencies testDependencies() => Dependencies(
  client: MockClient((request) async {
    const account =
        '{"accountId":"a","profileId":"p","name":"Maki House","accountType":"BRAND","status":"ACTIVE"}';
    final json = switch (request.url.path) {
      '/api/v1/auth/sessions' =>
        '{"account":$account,"accessToken":"test","tokenType":"Bearer","expiresAt":"2099-01-01T00:00:00Z"}',
      '/api/v1/campaigns/mine' => '{"items":[],"page":0,"size":1,"total":0}',
      _ => throw StateError('Unexpected request ${request.url.path}'),
    };
    return http.Response(json, 200);
  }),
);

void main() {
  testWidgets('changes the navigation stack on login and logout', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(CollabPro(testDependencies(), AppLinks()));
    await tester.pumpAndSettle();
    expect(find.text('Conecta marcas con talento real'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Ya tengo cuenta'), 150);
    await tester.tap(find.text('Ya tengo cuenta'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'brand@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'password');
    await tester.tap(find.text('Ingresar'));
    await tester.pumpAndSettle();
    expect(find.text('Hola, Maki House'), findsOneWidget);
    expect(find.text('0 campañas propias'), findsOneWidget);
    expect(find.text('Iniciar sesión', skipOffstage: false), findsNothing);

    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(find.text('Conecta marcas con talento real'), findsOneWidget);
    expect(find.text('Hola, Maki House', skipOffstage: false), findsNothing);
  });

  testWidgets('revoked session removes the private navigation stack', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    FlutterSecureStorage.setMockInitialValues({});
    final dependencies = testDependencies();
    await tester.pumpWidget(CollabPro(dependencies, AppLinks()));
    await tester.pumpAndSettle();
    await dependencies.session.signIn('brand@example.com', 'password');
    await tester.pumpAndSettle();
    expect(find.text('Hola, Maki House'), findsOneWidget);
    await dependencies.session.invalidateIfCurrent('test');
    await tester.pumpAndSettle();
    expect(find.text('Conecta marcas con talento real'), findsOneWidget);
    expect(find.text('Hola, Maki House', skipOffstage: false), findsNothing);
    expect(await dependencies.storage.read('collabpro.session'), isNull);
    await expectLater(
      dependencies.api.request('campaigns/mine', token: 'test'),
      throwsA(
        isA<Failure>().having((error) => error.code, 'code', 'SESSION_CHANGED'),
      ),
    );
  });

  test('validates the password recovery link', () {
    expect(
      passwordResetToken(Uri.parse('collabpro://password-reset?token=abc')),
      'abc',
    );
    expect(
      passwordResetToken(
        Uri.parse('collabpro://password-reset?token=a&token=b'),
      ),
      isNull,
    );
    expect(
      passwordResetToken(Uri.parse('https://password-reset?token=abc')),
      isNull,
    );
  });
}
