import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fixtures/sample_plan.dart';
import 'package:internship_deployment_reminder/domain/models.dart';
import 'package:internship_deployment_reminder/ui/schedule.dart';

void main() {
  testWidgets(
    'List and calendar open the same deployment group and confirmation state',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final today = manilaToday();
      final plan = createSamplePlan(today);
      final assignment = plan.assignments.first;
      String? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SchedulePanel(
              plan: plan,
              confirmations: {assignment.id: 'reported'},
              onGroup: (group) => opened = group.key,
            ),
          ),
        ),
      );
      expect(find.text('1 of 2 confirmed'), findsOneWidget);
      await tester.tap(find.text('Sample Wellness Centre').first);
      expect(opened, assignment.groupKey);
      opened = null;
      await tester.tap(find.text('Calendar'));
      await tester.pumpAndSettle();
      final card = find.byType(GroupCard);
      await tester.scrollUntilVisible(
        card,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      await tester.tap(card);
      expect(opened, assignment.groupKey);
      expect(find.text('1 of 2 confirmed'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
