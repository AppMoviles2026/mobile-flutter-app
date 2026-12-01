import 'dart:async';

import 'package:collabpro/core/presentation/ui.dart';
import 'package:collabpro/features/identity/application/manage_business_profile.dart';
import 'package:collabpro/features/identity/domain/business_profile.dart';
import 'package:collabpro/features/identity/presentation/business_profile_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> prepare(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.binding.setSurfaceSize(const Size(500, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  }

  testWidgets(
    'visible data updates without a refresh button or loading flash',
    (tester) async {
      await prepare(tester);
      var reads = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AsyncContent(
              Future.value(1),
              (value) => [Text('Total $value')],
              load: () async {
                reads++;
                return 2;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Total 1'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(reads, 1);
      expect(find.text('Total 2'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    },
  );

  testWidgets(
    'covered routes stop querying and refresh immediately on return',
    (tester) async {
      await prepare(tester);
      var reads = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  AsyncContent(
                    Future.value(1),
                    (value) => [Text('Total $value')],
                    load: () async => ++reads,
                  ),
                  TextButton(
                    onPressed: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => Scaffold(
                          appBar: AppBar(),
                          body: const Text('Detalle'),
                        ),
                      ),
                    ),
                    child: const Text('Abrir'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 10));
      expect(reads, 0);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(reads, 1);
    },
  );

  testWidgets(
    'backgrounding discards late reads and prevents overlapping requests',
    (tester) async {
      await prepare(tester);
      var reads = 0;
      final response = Completer<int>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AsyncContent(
              Future.value(1),
              (value) => [Text('Total $value')],
              load: () {
                reads++;
                return reads == 1 ? response.future : Future.value(3);
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 5));
      expect(reads, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      response.complete(2);
      await tester.pump(const Duration(seconds: 10));
      expect(reads, 1);
      expect(find.text('Total 1'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(find.text('Total 3'), findsOneWidget);
    },
  );

  testWidgets(
    'an old automatic response cannot replace a newer filtered result',
    (tester) async {
      await prepare(tester);
      final response = Completer<int>();
      var future = Future.value(1);
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return Scaffold(
                body: AsyncContent(
                  future,
                  (value) => [Text('Total $value')],
                  load: () => response.future,
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      update(() {
        future = Future.value(10);
      });
      await tester.pumpAndSettle();
      response.complete(2);
      await tester.pumpAndSettle();
      expect(find.text('Total 10'), findsOneWidget);
    },
  );

  testWidgets(
    'automatic profile reads preserve edits made while a request is in flight',
    (tester) async {
      await prepare(tester);
      final repository = ProfileFake();
      await tester.pumpWidget(
        MaterialApp(
          home: BusinessProfileScreen(
            ManageBusinessProfile(repository),
            () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final pending = Completer<BusinessProfile>();
      repository.next = pending.future;
      await tester.pump(const Duration(seconds: 5));
      await tester.enterText(
        find.widgetWithText(TextField, 'Nombre comercial'),
        'Mi edición',
      );
      pending.complete(
        const BusinessProfile('profile', 'Nombre remoto', '', '', '', 1),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mi edición'), findsOneWidget);
      expect(find.text('Nombre remoto'), findsNothing);
      final reads = repository.reads;
      await tester.pump(const Duration(seconds: 10));
      expect(repository.reads, reads);
      expect(repository.writes, 0);
    },
  );
}

class ProfileFake implements BusinessProfileRepository {
  int reads = 0, writes = 0;
  Future<BusinessProfile>? next;
  @override
  Future<BusinessProfile> load() {
    reads++;
    return next ??
        Future.value(
          const BusinessProfile('profile', 'Ayni Café', '', '', '', 0),
        );
  }

  @override
  Future<BusinessProfile> save(BusinessProfile value) async {
    writes++;
    return value;
  }
}
