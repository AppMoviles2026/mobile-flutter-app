import 'dart:async';

import 'package:collabpro/core/domain/failure.dart';
import 'package:collabpro/features/campaign/application/application_workspace.dart';
import 'package:collabpro/features/campaign/application/campaign_workflows.dart';
import 'package:collabpro/features/campaign/domain/campaign.dart';
import 'package:collabpro/features/campaign/presentation/campaign_editor.dart';
import 'package:collabpro/features/campaign/presentation/campaign_screens.dart';
import 'package:collabpro/features/campaign/presentation/campaign_view_model.dart';
import 'package:collabpro/features/campaign/presentation/proposal_screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'sprint_three_contracts_test.dart' show MemoryStore;

import 'package:collabpro/features/campaign/infrastructure/secure_drafts.dart';

Campaign campaign({DateTime? deadline}) => Campaign(
  id: 'campaign',
  brandId: 'brand',
  brandName: 'Marca',
  basics: const CampaignBasics(
    'Campaña',
    'Objetivo',
    '',
    'Comida',
    'Audiencia',
    'Lima',
  ),
  status: CampaignStatus.open,
  acceptsApplications: true,
  deadline: deadline ?? DateTime.utc(2099),
  requirements: const [
    Requirement(
      'Visitar Lima',
      true,
      RequirementRule.manualConfirmation,
      id: 'requirement',
    ),
  ],
);
Proposal proposal({
  int version = 0,
  String message = 'Original',
  ApplicationStatus status = ApplicationStatus.pending,
  String id = 'proposal',
  String campaignId = 'campaign',
}) => Proposal(
  id: id,
  campaignId: campaignId,
  title: 'Campaña',
  brand: 'Marca',
  message: message,
  status: status,
  submittedAt: DateTime.utc(2026),
  confirmed: {'requirement'},
  version: version,
);

class CampaignStub implements CampaignRepository {
  Campaign value = campaign();
  @override
  Future<Campaign> details(String id) async => value;
  @override
  Future<PagedResult<Campaign>> search(
    CampaignSearch filters,
    int page, {
    int size = 10,
  }) async => PagedResult([value], 20, page, 10);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class ApplicationsStub implements ApplicationRepository {
  final rows = <Proposal>[];
  final sends = <(String, Set<String>, String)>[];
  int updates = 0, cancellations = 0;
  Future<Proposal> Function(String, Set<String>, String)? onSubmit;
  Future<Proposal> Function(String, int)? onUpdate;
  Future<Proposal> Function(int)? onCancel;
  Future<Proposal> Function(String)? onDetail;
  Future<PagedResult<Proposal>> Function(int)? onPage;
  @override
  Future<PagedResult<Proposal>> applications(int page, {int size = 10}) async =>
      onPage == null
      ? PagedResult(rows.toList(), rows.length, page, size)
      : onPage!(page);
  @override
  Future<Proposal> application(String id) async =>
      onDetail == null ? rows.singleWhere((p) => p.id == id) : onDetail!(id);
  @override
  Future<Proposal> submit(
    String campaign,
    String message,
    Set<String> confirmed,
    String key,
  ) async {
    sends.add((message, Set.of(confirmed), key));
    if (onSubmit != null) return onSubmit!(message, confirmed, key);
    final result = proposal(message: message);
    rows.add(result);
    return result;
  }

  @override
  Future<Proposal> update(String id, String message, int version) async {
    updates++;
    if (onUpdate != null) return onUpdate!(message, version);
    final result = proposal(version: version + 1, message: message);
    rows
      ..clear()
      ..add(result);
    return result;
  }

  @override
  Future<Proposal> cancel(String id, int version) async {
    cancellations++;
    if (onCancel != null) return onCancel!(version);
    final result = proposal(
      version: version + 1,
      status: ApplicationStatus.cancelled,
    );
    rows
      ..clear()
      ..add(result);
    return result;
  }
}

void main() {
  late CampaignStub campaigns;
  late ApplicationsStub applications;
  late ApplicationWorkspace editor;
  setUp(() {
    campaigns = CampaignStub();
    applications = ApplicationsStub();
    editor = ApplicationWorkspace(
      'campaign',
      campaigns,
      applications,
      () => 'stable-key',
    );
  });
  test(
    'finds a cancelled application and does not allow another submission',
    () async {
      applications.rows.add(proposal(status: ApplicationStatus.cancelled));
      await editor.load();
      expect(editor.base!.status, ApplicationStatus.cancelled);
      await expectLater(editor.save(), throwsA(isA<Failure>()));
      expect(applications.sends, isEmpty);
    },
  );
  test('checks every page including terminal applications', () async {
    applications.rows.add(proposal(status: ApplicationStatus.cancelled));
    applications.onPage = (page) async => page == 0
        ? PagedResult([proposal(id: 'other', campaignId: 'other')], 2, 0, 1)
        : PagedResult(applications.rows.toList(), 2, 1, 1);
    await editor.load();
    expect(editor.base!.id, 'proposal');
  });
  test('incomplete listing never enables a new submission', () async {
    applications.onPage = (_) async => const PagedResult([], 1, 0, 100);
    await expectLater(editor.load(), throwsA(isA<Failure>()));
    expect(editor.checked, isFalse);
    await expectLater(editor.save(), throwsA(isA<Failure>()));
  });
  test('a changed total rejects an uncertain absence', () async {
    applications.onPage = (page) async => page == 0
        ? PagedResult([proposal(id: 'other', campaignId: 'other')], 2, 0, 1)
        : const PagedResult([], 0, 1, 1);
    await expectLater(editor.load(), throwsA(isA<Failure>()));
    expect(editor.checked, isFalse);
  });
  test(
    'a lost submit reuses the exact key message and confirmations',
    () async {
      await editor.load();
      editor.message = 'Mi propuesta';
      editor.confirmed = {'requirement'};
      applications.onSubmit = (_, _, _) async =>
          throw const Failure('timeout', uncertain: true);
      await expectLater(editor.save(), throwsA(isA<Failure>()));
      editor.message = 'Otra propuesta';
      editor.confirmed = {};
      await expectLater(editor.save(), throwsA(isA<Failure>()));
      expect(applications.sends.map((e) => e.$1), everyElement('Mi propuesta'));
      expect(applications.sends.map((e) => e.$3), everyElement('stable-key'));
      expect(applications.sends.last.$2, {'requirement'});
    },
  );
  test(
    'finds a recorded submit whose response was lost even after cancellation',
    () async {
      await editor.load();
      editor.message = 'Mi propuesta';
      editor.confirmed = {'requirement'};
      applications.onSubmit = (text, _, _) async {
        applications.rows.add(
          proposal(message: text, status: ApplicationStatus.cancelled),
        );
        throw const Failure('timeout', uncertain: true);
      };
      await expectLater(editor.save(), throwsA(isA<Failure>()));
      await editor.verify();
      expect(editor.pending, isNull);
      expect(editor.base!.status, ApplicationStatus.cancelled);
      expect(applications.sends, hasLength(1));
    },
  );
  test(
    'conflict preserves local text and requires an explicit resolution',
    () async {
      applications.rows.add(proposal());
      await editor.load();
      editor.message = 'Local';
      applications.rows[0] = proposal(version: 1, message: 'Otro cliente');
      await editor.verify();
      expect(editor.message, 'Local');
      expect(editor.latest!.message, 'Otro cliente');
      await expectLater(editor.save(), throwsA(isA<Failure>()));
      editor.resolve(keepLocal: true);
      expect(editor.message, 'Local');
      expect(editor.base!.version, 1);
      expect(applications.updates, 0);
      await editor.save();
      expect(applications.rows.single.message, 'Local');
    },
  );
  test(
    'remote resolution only replaces text when explicitly selected',
    () async {
      applications.rows.add(proposal());
      await editor.load();
      editor.message = 'Local';
      applications.rows[0] = proposal(version: 1, message: 'Remoto');
      await editor.verify();
      editor.resolve(keepLocal: false);
      expect(editor.message, 'Remoto');
    },
  );
  test('lost update is confirmed by reading without a second write', () async {
    applications.rows.add(proposal());
    await editor.load();
    editor.message = 'Editado';
    applications.onUpdate = (message, version) async {
      applications.rows[0] = proposal(message: message, version: version + 1);
      throw const Failure('timeout', uncertain: true);
    };
    await expectLater(editor.save(), throwsA(isA<Failure>()));
    await editor.verify();
    expect(editor.pending, isNull);
    expect(editor.message, 'Editado');
    expect(applications.updates, 1);
  });
  test('lost cancellation is confirmed without cancelling twice', () async {
    final original = proposal();
    applications.rows.add(original);
    await editor.load();
    applications.onCancel = (version) async {
      applications.rows[0] = proposal(
        version: version + 1,
        status: ApplicationStatus.cancelled,
      );
      throw const Failure('timeout', uncertain: true);
    };
    await expectLater(editor.cancel(original), throwsA(isA<Failure>()));
    await editor.verify();
    expect(editor.pending, isNull);
    expect(editor.base!.status, ApplicationStatus.cancelled);
    expect(applications.cancellations, 1);
  });
  test('double save does not dispatch two submissions', () async {
    await editor.load();
    editor.message = 'Mensaje';
    editor.confirmed = {'requirement'};
    final response = Completer<Proposal>();
    applications.onSubmit = (_, _, _) => response.future;
    final first = editor.save();
    expect(await editor.save(), isNull);
    final result = proposal(message: 'Mensaje');
    applications.rows.add(result);
    response.complete(result);
    await first;
    expect(applications.sends, hasLength(1));
  });
  test('a lost submission can be retried after the campaign closes', () async {
    await editor.load();
    editor.message = 'Mensaje';
    editor.confirmed = {'requirement'};
    applications.onSubmit = (_, _, _) async =>
        throw const Failure('timeout', uncertain: true);
    await expectLater(editor.save(), throwsA(isA<Failure>()));
    campaigns.value = campaign(deadline: DateTime.utc(2020));
    await editor.load();
    await expectLater(editor.save(), throwsA(isA<Failure>()));
    expect(applications.sends, hasLength(2));
  });
  test(
    'a read failure after a successful write preserves the pending operation',
    () async {
      await editor.load();
      editor.message = 'Registrado';
      editor.confirmed = {'requirement'};
      applications.onDetail = (_) async =>
          throw const Failure('Not found yet', status: 404);
      await expectLater(editor.save(), throwsA(isA<Failure>()));
      expect(editor.pending, isNotNull);
      expect(applications.sends, hasLength(1));
      applications.onDetail = null;
      await editor.verify();
      expect(editor.pending, isNull);
      expect(editor.base!.message, 'Registrado');
      expect(applications.sends, hasLength(1));
    },
  );
  test('draft storage keeps incomplete dates and quantities without validating them', () async {
    final drafts = SecureDrafts(MemoryStore(), 'owner');
    final raw = {
      'fields': {'Cierre de postulaciones': '2026-'},
      'deliveries': [
        {'quantity': 'abc'},
      ],
    };
    await drafts.save(CampaignDraft(campaign().basics, editor: raw));
    expect((await drafts.load())!.editor, raw);
  });
  test(
    'draft storage serializes a write before a later read or clear',
    () async {
      final drafts = SecureDrafts(MemoryStore(), 'owner');
      final save = drafts.save(CampaignDraft(campaign().basics));
      final read = drafts.load();
      await save;
      expect(await read, isNotNull);
      final clear = drafts.clear();
      expect(await drafts.load(), isNull);
      await clear;
    },
  );

  CampaignViewModel model() => CampaignViewModel(
    campaigns,
    applications,
    SecureDrafts(MemoryStore(), 'owner'),
    'brand',
  );
  Future<void> show(WidgetTester tester, Widget child) async {
    await tester.binding.setSurfaceSize(const Size(600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: child));
    await tester.pumpAndSettle();
  }

  testWidgets('selected creator can propose or consult the agreement', (
    tester,
  ) async {
    applications.rows.add(proposal(status: ApplicationStatus.selected));
    final vm = model();
    addTearDown(vm.dispose);
    String? selected;
    vm.proposeAgreement = (id) async {
      selected = id;
    };
    await show(tester, ProposalDetail(vm, 'proposal'));
    await tester.tap(find.text('Proponer o consultar acuerdo'));
    await tester.pumpAndSettle();
    expect(selected, 'proposal');
  });
  testWidgets('new proposal text survives leaving and reopening the form', (
    tester,
  ) async {
    final vm = model();
    addTearDown(vm.dispose);
    await show(tester, ProposalForm(vm, campaign: campaign()));
    await tester.enterText(find.byType(TextField).first, 'Trabajo local');
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      MaterialApp(home: ProposalForm(vm, campaign: campaign())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Trabajo local'), findsOneWidget);
  });
  testWidgets(
    'an unsaved invalid campaign is restored from automatic storage',
    (tester) async {
      final vm = model();
      addTearDown(vm.dispose);
      await show(tester, CampaignEditor(vm));
      await tester.enterText(
        find.byType(TextField).first,
        'Campaña sin terminar',
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        MaterialApp(home: CampaignEditor(vm, resume: true)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Campaña sin terminar'), findsOneWidget);
    },
  );
  testWidgets('dirty search filters disable pagination until applied', (
    tester,
  ) async {
    final vm = model();
    addTearDown(vm.dispose);
    await show(tester, Scaffold(body: CampaignList(vm, false)));
    await tester.enterText(find.byType(TextField).first, 'Nuevo filtro');
    await tester.pump();
    expect(find.textContaining('filtros anteriores'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Siguiente'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Siguiente'),
          )
          .onPressed,
      isNull,
    );
  });
  testWidgets(
    'automatic draft keeps incomplete conditions when leaving the second step',
    (tester) async {
      final vm = model();
      addTearDown(vm.dispose);
      await show(tester, CampaignEditor(vm));
      Finder field(String label) => find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == label,
      );
      for (final label in [
        'Título',
        'Objetivo',
        'Categoría',
        'Público objetivo',
      ]) {
        await tester.enterText(field(label), 'Dato');
      }
      await tester.scrollUntilVisible(
        find.text('Continuar a condiciones'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Continuar a condiciones'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Cierre de postulaciones'), '2026-');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        MaterialApp(home: CampaignEditor(vm, resume: true)),
      );
      await tester.pumpAndSettle();
      expect(find.text('2026-'), findsOneWidget);
      expect(find.text('Condiciones de la campaña'), findsOneWidget);
    },
  );

  testWidgets(
    'campaign deadline disables submitting without a manual refresh',
    (tester) async {
      var now = DateTime.utc(2026);
      campaigns.value = campaign(deadline: now.add(const Duration(seconds: 1)));
      final vm = model();
      addTearDown(vm.dispose);
      await show(
        tester,
        CampaignDetail(vm, 'campaign', brand: false, now: () => now),
      );
      expect(find.text('Preparar o consultar mi postulación'), findsOneWidget);
      now = now.add(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Preparar o consultar mi postulación'), findsNothing);
      expect(find.text('Consultar mi postulación'), findsOneWidget);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    },
  );
}
