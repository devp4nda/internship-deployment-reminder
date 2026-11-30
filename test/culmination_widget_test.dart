import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:internship_deployment_reminder/app_controller.dart';
import 'package:internship_deployment_reminder/domain/culmination.dart';
import 'package:internship_deployment_reminder/domain/models.dart';
import 'package:internship_deployment_reminder/ui/culmination.dart';
import 'package:internship_deployment_reminder/ui/design.dart';
import 'package:internship_deployment_reminder/ui/home.dart';
import 'package:internship_deployment_reminder/ui/management.dart';
import 'package:internship_deployment_reminder/ui/schedule.dart';
import 'fixtures/controller_fakes.dart';

Plan testPlan({bool future = false}) {
  final today = manilaToday();
  return Plan(
    id: 'synthetic-culmination-ui',
    label: 'Synthetic UI plan',
    filename: 'synthetic.xlsx',
    importedAt: today,
    assignments: [
      Assignment(
        student: 'Alex Synthetic',
        studentKey: 'synthetic:alex',
        rotation: 3,
        setting: 'Educational',
        hte: 'Educational Setting',
        start: today.subtract(const Duration(days: 7)),
        end: today.add(Duration(days: future ? 2 : 0)),
      ),
    ],
  );
}

void size(WidgetTester tester, {bool narrow = false}) {
  tester.view.physicalSize = narrow
      ? const Size(320, 740)
      : const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget host(Widget child, {double scale = 1}) => MaterialApp(
  theme: deploymentTheme(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: Scaffold(body: child),
);
Future<void> reveal(
  WidgetTester tester,
  Finder target, {
  double delta = 200,
}) async {
  await tester.scrollUntilVisible(
    target,
    delta,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 80,
  );
  await tester.pumpAndSettle();
}

Future<void> choose<T>(WidgetTester tester, String text) async {
  final field = find.byType(DropdownButtonFormField<T>);
  await reveal(tester, field);
  await tester.tap(field);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Coordinator confirms a suggestion and records intention and actual attendance',
    (tester) async {
      size(tester);
      final p = testPlan(), store = MemoryPlanStore();
      final controller = AppController(store, RecordingReminders())..active = p;
      addTearDown(controller.dispose);
      final id = p.assignments.single.id;
      controller.confirmations[id] = 'original-reporting-timestamp';
      await tester.pumpWidget(
        host(
          CulminationScreen(
            event: CulminationActivity(p.groups.single),
            controller: controller,
          ),
        ),
      );
      await reveal(tester, find.text('Confirm suggested date'));
      await tester.tap(find.text('Confirm suggested date'));
      await tester.pumpAndSettle();
      await choose<AttendanceIntent>(tester, 'Planning to attend');
      await choose<AttendanceOutcome>(tester, 'Attended');
      await reveal(tester, find.text('Save culmination details'));
      await tester.tap(find.text('Save culmination details'));
      await tester.pumpAndSettle();
      final saved = controller.culminations[p.groups.single.key]!;
      expect(saved.state, CulminationState.confirmed);
      expect(saved.date, p.assignments.single.end);
      expect(saved.intent, AttendanceIntent.planning);
      expect(saved.outcome, AttendanceOutcome.attended);
      expect(controller.confirmations[id], 'original-reporting-timestamp');
      expect(p.assignments.single.id, id);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Cancelling after attendance requires explicit reset acknowledgement',
    (tester) async {
      size(tester);
      final p = testPlan(), store = MemoryPlanStore();
      final r = CulminationRecord(
        groupKey: p.groups.single.key,
        state: CulminationState.confirmed,
        date: manilaToday(),
        intent: AttendanceIntent.planning,
        outcome: AttendanceOutcome.attended,
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      );
      final controller = AppController(store, RecordingReminders())
        ..active = p
        ..culminations = {r.groupKey: r};
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        host(
          CulminationScreen(
            event: CulminationActivity(p.groups.single, r),
            controller: controller,
          ),
        ),
      );
      await choose<CulminationState>(tester, 'Cancelled / not scheduled');
      await reveal(tester, find.text('Save culmination details'));
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save culmination details'),
            )
            .onPressed,
        isNull,
      );
      await reveal(tester, find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Save culmination details'));
      await tester.tap(find.text('Save culmination details'));
      await tester.pumpAndSettle();
      expect(
        controller.culminations[r.groupKey]!.state,
        CulminationState.cancelled,
      );
      expect(
        controller.culminations[r.groupKey]!.outcome,
        AttendanceOutcome.unknown,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Future attendance is disabled; archived editor is read only', (
    tester,
  ) async {
    size(tester);
    final p = testPlan(future: true),
        group = testPlan(future: true).groups.single;
    final r = CulminationRecord(
      groupKey: group.key,
      state: CulminationState.confirmed,
      date: group.placement.end,
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
    );
    final controller = AppController(MemoryPlanStore(), RecordingReminders())
      ..active = p;
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      host(
        CulminationScreen(
          event: CulminationActivity(group, r),
          controller: controller,
        ),
      ),
    );
    await reveal(tester, find.byType(DropdownButton<AttendanceOutcome>));
    expect(
      tester
          .widget<DropdownButton<AttendanceOutcome>>(
            find.byType(DropdownButton<AttendanceOutcome>),
          )
          .onChanged,
      isNull,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      host(
        CulminationScreen(event: CulminationActivity(group, r), readOnly: true),
      ),
    );
    expect(find.text('Save culmination details'), findsNothing);
    expect(
      find.byType(DropdownButtonFormField<CulminationState>),
      findsNothing,
    );
    expect(find.text('Saved plan · Read only'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Culmination-only dates appear in List and Calendar and link to the same event',
    (tester) async {
      size(tester);
      final p = testPlan();
      String? opened;
      await tester.pumpWidget(
        host(
          SchedulePanel(
            plan: p,
            confirmations: const {},
            onGroup: (_) {},
            onCulmination: (e) => opened = e.key,
          ),
        ),
      );
      await tester.tap(find.text('Culminations'));
      await tester.pumpAndSettle();
      await reveal(tester, find.byType(CulminationCard));
      await tester.tap(find.byType(CulminationCard));
      expect(opened, p.groups.single.key);
      await reveal(tester, find.text('Calendar'), delta: -250);
      await tester.tap(find.text('Calendar'));
      await tester.pumpAndSettle();
      await reveal(tester, find.byType(CulminationCard));
      expect(find.text('Suggested · Unconfirmed'), findsOneWidget);
      expect(find.byType(GroupCard), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Home excludes declined events but Schedule and history retain them',
    (tester) async {
      size(tester);
      final p = testPlan();
      final r = CulminationRecord(
        groupKey: p.groups.single.key,
        intent: AttendanceIntent.declined,
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      );
      final records = {r.groupKey: r};
      await tester.pumpWidget(
        host(
          HomePanel(
            plan: p,
            confirmations: const {},
            onGroup: (_) {},
            onStudents: (_) {},
            culminationRecords: records,
          ),
        ),
      );
      await reveal(
        tester,
        find.text('Culmination Activities · Today and next 7 days'),
      );
      expect(find.byType(CulminationCard), findsNothing);
      final store = MemoryPlanStore()..eventRecords[p.id] = records;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(host(HistoryScreen(p, store)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Culminations'));
      await tester.pumpAndSettle();
      await reveal(tester, find.byType(CulminationCard));
      expect(find.text('Attendance intention: Not attending'), findsOneWidget);
      await tester.tap(find.byType(CulminationCard));
      await tester.pumpAndSettle();
      expect(find.text('Save culmination details'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Culmination forms and mixed schedules fit narrow screens with large text',
    (tester) async {
      size(tester, narrow: true);
      final p = testPlan();
      final controller = AppController(MemoryPlanStore(), RecordingReminders())
        ..active = p;
      addTearDown(controller.dispose);
      for (final page in [
        CulminationScreen(
          event: CulminationActivity(p.groups.single),
          controller: controller,
        ),
        SchedulePanel(plan: p, confirmations: const {}, onGroup: (_) {}),
      ]) {
        await tester.pumpWidget(host(page, scale: 2));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -550));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );
}
