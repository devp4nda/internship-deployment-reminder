import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:internship_deployment_reminder/app_controller.dart';
import 'package:internship_deployment_reminder/domain/models.dart';
import 'package:internship_deployment_reminder/domain/student_schedule.dart';
import 'package:internship_deployment_reminder/ui/design.dart';
import 'package:internship_deployment_reminder/ui/home.dart';
import 'package:internship_deployment_reminder/ui/management.dart';
import 'package:internship_deployment_reminder/ui/schedule.dart';
import 'package:internship_deployment_reminder/ui/students.dart';
import 'fixtures/controller_fakes.dart';

Plan samplePlan() {
  final today = manilaToday();
  return Plan(
    id: 'synthetic-hte-label',
    label: 'Synthetic label checks',
    filename: 'synthetic.xlsx',
    importedAt: today,
    assignments: [
      for (final educational in [true, false])
        Assignment(
          student: educational ? 'Alex Sample' : 'Jamie Sample',
          studentKey: educational ? 'synthetic:alex' : 'synthetic:jamie',
          rotation: 1,
          setting: educational ? 'Educational' : 'Clinical',
          hte: educational ? 'Educational Setting' : 'Example Clinic',
          start: today,
          end: today.add(const Duration(days: 10)),
        ),
    ],
  );
}

Widget host(Widget child) => MaterialApp(
  theme: deploymentTheme(),
  home: Scaffold(body: child),
);

void screen(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 50,
  );
  await tester.pumpAndSettle();
}

void main() {
  test('Only the exact legacy HTE receives the presentation alias', () {
    expect(displayHteName('Educational Setting'), 'Educational UMTC');
    expect(displayHteName('  EDUCATIONAL   setting  '), 'Educational UMTC');
    for (final name in [
      'Educational',
      'Educational UMTC',
      'Other Educational Setting',
      'Example Clinic',
    ]) {
      expect(displayHteName(name), name);
    }
  });

  test(
    'Display alias preserves serialized records and replacement carryover',
    () {
      final original = samplePlan();
      final assignment = original.assignments.first;
      final serialized = original.toJson();
      final id = assignment.id;
      final key = assignment.groupKey;
      final records = {id: '2026-10-25T01:00:00.000Z'};
      expect(displayHteName(assignment.hte), 'Educational UMTC');
      final reloaded = Plan.fromJson(serialized);
      final diff = PlanDiff(original, reloaded, records);
      expect(reloaded.assignments.first.hte, 'Educational Setting');
      expect(reloaded.assignments.first.setting, 'Educational');
      expect(reloaded.assignments.first.id, id);
      expect(reloaded.assignments.first.groupKey, key);
      expect(original.toJson(), serialized);
      expect(diff.carried, records);
      expect(diff.added, isEmpty);
      expect(diff.removed, isEmpty);
    },
  );

  testWidgets('Home, student timeline and roster display the new HTE label', (
    tester,
  ) async {
    screen(tester);
    final plan = samplePlan();
    final store = MemoryPlanStore();
    final controller = AppController(store, RecordingReminders());
    addTearDown(controller.dispose);
    final group = plan.groupsByKey[plan.assignments.first.groupKey]!;
    final records = {plan.assignments.first.id: 'reported'};
    controller.confirmations = Map.of(records);
    final schedule = StudentSchedule([plan.assignments.first], manilaToday());
    for (final page in [
      HomePanel(
        plan: plan,
        confirmations: records,
        onGroup: (_) {},
        onStudents: (_) {},
      ),
      StudentTimeline(
        schedule: schedule,
        plan: plan,
        confirmations: records,
        onGroup: (_) {},
      ),
      GroupDetails(group, controller),
    ]) {
      await tester.pumpWidget(host(page));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Educational UMTC').first);
      expect(find.text('Educational UMTC'), findsWidgets);
      expect(find.text('Educational Setting'), findsNothing);
      expect(tester.takeException(), isNull);
      // Unmount nested scroll/navigation state before the next screen.
      await tester.pumpWidget(const SizedBox());
    }
    expect(controller.confirmations, records);
    expect(plan.assignments.first.hte, 'Educational Setting');
  });

  testWidgets('Students can search either the new or original HTE name', (
    tester,
  ) async {
    screen(tester);
    await tester.pumpWidget(
      host(StudentsPanel(samplePlan(), onStudent: (_) {})),
    );
    for (final query in ['Educational UMTC', 'Educational Setting']) {
      await tester.enterText(find.byType(TextField), query);
      await tester.pumpAndSettle();
      expect(find.text('1 of 2 students'), findsOneWidget);
      expect(find.text('Alex Sample'), findsOneWidget);
      expect(find.text('Jamie Sample'), findsNothing);
      expect(find.text('Educational UMTC'), findsWidgets);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is Text && widget.data == 'Educational Setting',
        ),
        findsNothing,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('HTE filter uses the original value in both schedule modes', (
    tester,
  ) async {
    screen(tester);
    final plan = samplePlan();
    final assignment = plan.assignments.first;
    String? opened;
    await tester.pumpWidget(
      host(
        SchedulePanel(
          plan: plan,
          confirmations: {assignment.id: 'reported'},
          onGroup: (group) => opened = group.key,
        ),
      ),
    );
    await tester.tap(find.byKey(ValueKey('${plan.id}:null')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Educational UMTC').last);
    await tester.pumpAndSettle();
    final card = find.byType(GroupCard);
    await reveal(tester, card);
    expect(card, findsOneWidget);
    expect(find.text('Example Clinic'), findsNothing);
    await tester.tap(card);
    expect(opened, assignment.groupKey);
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    scroll.position.jumpTo(scroll.position.minScrollExtent);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calendar'));
    await tester.pumpAndSettle();
    await reveal(tester, card);
    expect(card, findsOneWidget);
    expect(find.text('Educational UMTC'), findsWidgets);
    expect(find.text('Educational Setting'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Archived schedule and read-only roster use the display alias', (
    tester,
  ) async {
    screen(tester);
    final plan = samplePlan();
    final store = MemoryPlanStore()
      ..records[plan.assignments.first.id] = 'reported';
    await tester.pumpWidget(host(HistoryScreen(plan, store)));
    await tester.pumpAndSettle();
    final aliasInCard = find.descendant(
      of: find.byType(GroupCard),
      matching: find.text('Educational UMTC'),
    );
    await reveal(tester, aliasInCard);
    await tester.tap(aliasInCard);
    await tester.pumpAndSettle();
    expect(find.text('Saved deployment roster'), findsOneWidget);
    expect(find.text('Educational UMTC'), findsWidgets);
    expect(find.text('Educational Setting'), findsNothing);
    expect(find.text('1 of 1 confirmed reported'), findsOneWidget);
    expect(find.text('Clear group confirmations'), findsNothing);
    expect(store.records.keys, [plan.assignments.first.id]);
    expect(tester.takeException(), isNull);
  });
}
