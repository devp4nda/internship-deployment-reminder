import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:internship_deployment_reminder/domain/models.dart';
import 'package:internship_deployment_reminder/domain/student_schedule.dart';
import 'package:internship_deployment_reminder/ui/design.dart';
import 'package:internship_deployment_reminder/ui/home.dart';
import 'package:internship_deployment_reminder/ui/schedule.dart';
import 'package:internship_deployment_reminder/ui/students.dart';

final today = DateTime.utc(2026, 10, 13);
Assignment sample(String name, int rotation, int month, int start, int end) =>
    Assignment(
      student: name,
      studentKey: 'fictional:$name',
      rotation: rotation,
      setting: ['Clinical', 'Counseling', 'Educational', 'IO'][rotation - 1],
      hte: [
        'Sample Wellness Centre',
        'Example Guidance Office',
        'Demo Learning Centre',
        'Fictional Workplace',
      ][rotation - 1],
      start: DateTime.utc(2026, month, start),
      end: DateTime.utc(2026, month, end),
    );
final plan = Plan(
  id: 'fictional-gap-plan',
  label: 'Fictional semester',
  filename: 'Fictional sample',
  importedAt: today,
  demo: true,
  assignments: [
    sample('Alex Sample', 1, 10, 1, 1),
    sample('Alex Sample', 2, 10, 16, 31),
    sample('Alex Sample', 3, 11, 1, 16),
    sample('Alex Sample', 4, 12, 1, 20),
    sample('Jamie Example', 1, 10, 1, 31),
    sample('Morgan Demo', 1, 10, 20, 31),
    sample('Casey Fictional', 1, 9, 1, 30),
  ],
);

void screenSize(WidgetTester tester, [Size size = const Size(412, 915)]) {
  tester.view.physicalSize = size;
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

void main() {
  testWidgets(
    'Home gap monitor opens filtered directory, then timeline and the same roster',
    (tester) async {
      screenSize(tester);
      String? opened;
      await tester.pumpWidget(
        MaterialApp(
          theme: deploymentTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: HomePanel(
                plan: plan,
                confirmations: const {},
                today: today,
                onGroup: (_) {},
                onStudents: (filter) => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => Scaffold(
                      body: StudentsPanel(
                        plan,
                        filter: filter,
                        today: today,
                        onStudent: (student) => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => StudentTimeline(
                              schedule: student,
                              plan: plan,
                              confirmations: const {},
                              onGroup: (g) => opened = g.key,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.ensureVisible(find.text('Between rotations'));
      await tester.tap(find.text('Between rotations'));
      await tester.pumpAndSettle();
      expect(find.text('1 of 4 students'), findsOneWidget);
      expect(find.text('In 3 days'), findsOneWidget);
      await tester.ensureVisible(find.text('Alex Sample'));
      await tester.tap(find.text('Alex Sample'));
      await tester.pumpAndSettle();
      expect(find.text('Student rotations'), findsOneWidget);
      expect(
        find.text('4 rotations scheduled · 0 confirmed reported'),
        findsOneWidget,
      );
      expect(find.textContaining('14 full calendar days'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              widget.data == plan.assignments.first.hte &&
              widget.style?.fontSize == 15,
        ),
        200,
      );
      await tester.ensureVisible(find.text('Open deployment roster').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open deployment roster').first);
      expect(opened, plan.assignments.first.groupKey);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Directory searches institutions and handles an empty filter', (
    tester,
  ) async {
    screenSize(tester);
    await tester.pumpWidget(
      host(StudentsPanel(plan, today: today, onStudent: (_) {})),
    );
    await tester.enterText(find.byType(TextField), 'Example Guidance');
    await tester.pumpAndSettle();
    expect(find.text('1 of 4 students'), findsOneWidget);
    expect(find.text('Alex Sample'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'does not exist');
    await tester.pumpAndSettle();
    expect(find.text('0 of 4 students'), findsOneWidget);
    expect(find.textContaining('No students match'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Narrow screens and large text keep the new views usable', (
    tester,
  ) async {
    screenSize(tester, const Size(320, 740));
    final schedule = studentSchedules(plan, today).first;
    for (final child in <Widget>[
      HomePanel(
        plan: plan,
        confirmations: const {},
        today: today,
        onGroup: (_) {},
        onStudents: (_) {},
      ),
      StudentsPanel(plan, today: today, onStudent: (_) {}),
      StudentTimeline(
        schedule: schedule,
        plan: plan,
        confirmations: const {},
        onGroup: (_) {},
      ),
      SchedulePanel(plan: plan, confirmations: const {}, onGroup: (_) {}),
    ]) {
      await tester.pumpWidget(host(child, scale: 2));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '${child.runtimeType}');
    }
  });

  testWidgets(
    'Student search remains scrollable with a keyboard on a small screen',
    (tester) async {
      screenSize(tester, const Size(320, 640));
      await tester.pumpWidget(
        host(StudentsPanel(plan, today: today, onStudent: (_) {}), scale: 2),
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.tap(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'Alex');
      await tester.pumpAndSettle();
      expect(find.text('1 of 4 students'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
