import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:internship_deployment_reminder/app_controller.dart';

import 'fixtures/sample_plan.dart';
import 'package:internship_deployment_reminder/main.dart';

import 'package:internship_deployment_reminder/ui/design.dart';
import 'fixtures/controller_fakes.dart';

void main() {
  testWidgets(
    'Confirm remaining preserves earlier timestamps and individual corrections update progress',
    (tester) async {
      final plan = createSamplePlan();
      final group = plan.groups.first;
      final first = group.assignments.first;
      const recorded = '2026-10-15T23:12:00Z';
      final store = MemoryPlanStore()..records[first.id] = recorded;
      final controller = AppController(store, RecordingReminders())
        ..active = plan
        ..confirmations = Map.of(store.records);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: deploymentTheme(),
          home: GroupDetails(group, controller),
        ),
      );
      await tester.ensureVisible(find.text('Confirm remaining (1)'));
      await tester.tap(find.text('Confirm remaining (1)'));
      await tester.pumpAndSettle();
      expect(store.records[first.id], recorded);
      expect(store.records.length, 2);
      expect(find.text('2 of 2 confirmed reported'), findsOneWidget);
      final checkbox = find.byType(CheckboxListTile).first;
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
      expect(store.records.length, 1);
      await tester.scrollUntilVisible(
        find.text('1 of 2 confirmed reported'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('1 of 2 confirmed reported'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
