import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:internship_deployment_reminder/app_controller.dart';
import 'package:internship_deployment_reminder/domain/models.dart';
import 'fixtures/controller_fakes.dart';

Assignment placement(
  String key,
  String start, {
  String student = 'Sample Intern',
}) => Assignment(
  student: student,
  studentKey: key,
  rotation: 1,
  setting: 'Clinical',
  hte: 'Example Institution',
  start: DateTime.parse('${start}T00:00:00Z'),
  end: DateTime.parse('${start}T00:00:00Z').add(const Duration(days: 20)),
);
Plan importedPlan(String id, [List<Assignment>? assignments]) => Plan(
  id: id,
  label: 'Sample imported semester',
  filename: 'Synthetic test data',
  importedAt: DateTime.utc(2026, 10, 13),
  assignments: assignments ?? [placement('sample:1', '2026-10-16')],
);

void main() {
  test(
    'Import enables morning summaries, requests permission and persists the choice',
    () async {
      final store = MemoryPlanStore(), reminders = RecordingReminders();
      final controller = AppController(store, reminders);
      addTearDown(controller.dispose);
      await controller.activate(importedPlan('new'));
      expect(controller.preferences.enabled, isTrue);
      expect(controller.preferences.followUpEnabled, isFalse);
      expect(jsonDecode(store.values['reminders']!)['enabled'], isTrue);
      expect(reminders.permissionRequests, 1);
      expect(reminders.lastPreferences!.enabled, isTrue);
      expect(controller.pendingReminders, 1);
    },
  );
  test(
    'Replacement re-enables summaries while preserving edited times and follow-up choice',
    () async {
      final store = MemoryPlanStore(), reminders = RecordingReminders();
      final controller = AppController(store, reminders)
        ..preferences = const ReminderPreferences(
          enabled: false,
          hour: 6,
          minute: 15,
          followUpEnabled: true,
          followUpHour: 18,
          followUpMinute: 30,
          snoozeMinutes: 45,
        );
      addTearDown(controller.dispose);
      await controller.activate(importedPlan('replacement'));
      final saved = ReminderPreferences.fromJson(
        jsonDecode(store.values['reminders']!),
      );
      expect(saved.enabled, isTrue);
      expect(
        [
          saved.hour,
          saved.minute,
          saved.followUpHour,
          saved.followUpMinute,
          saved.snoozeMinutes,
        ],
        [6, 15, 18, 30, 45],
      );
      expect(saved.followUpEnabled, isTrue);
    },
  );
  test(
    'Denied notification permission preserves the imported plan and exposes the permission message',
    () async {
      final store = MemoryPlanStore(),
          reminders = RecordingReminders(allowed: false);
      final controller = AppController(store, reminders);
      addTearDown(controller.dispose);
      await controller.activate(importedPlan('saved'));
      expect(controller.active!.id, 'saved');
      expect(controller.preferences.enabled, isTrue);
      expect(controller.notificationsAllowed, isFalse);
      expect(controller.pendingReminders, 0);
      expect(controller.reminderError, contains('Allow notifications'));
      expect(store.values['schedule_dirty'], 'true');
    },
  );
  test(
    'A failed save does not enable reminders or request notification permission',
    () async {
      final store = MemoryPlanStore()..failActivation = true;
      final reminders = RecordingReminders();
      final controller = AppController(store, reminders);
      addTearDown(controller.dispose);
      await expectLater(
        controller.activate(importedPlan('failed')),
        throwsStateError,
      );
      expect(controller.preferences.enabled, isFalse);
      expect(reminders.permissionRequests, 0);
      expect(store.savedPlans, isEmpty);
    },
  );
  test(
    'Morning selection includes only today and tomorrow and preserves distinct groups',
    () {
      final today = placement('one', '2026-10-13'),
          tomorrow = placement('two', '2026-10-14');
      final plan = importedPlan('selection', [
        today,
        tomorrow,
        placement('past', '2026-10-12'),
        placement('future', '2026-10-15'),
      ]);
      expect(
        morningSummaryGroups(
          plan,
          DateTime.utc(2026, 10, 13),
        ).map((g) => g.key).toSet(),
        {today.groupKey, tomorrow.groupKey},
      );
      expect(morningSummaryGroups(plan, DateTime.utc(2027)), isEmpty);
    },
  );
  test(
    'Follow-up excludes future groups and fully reported groups, retaining partial groups',
    () {
      final a = placement('one', '2026-10-13'),
          b = placement('two', '2026-10-13');
      final plan = importedPlan('follow-up', [
        a,
        b,
        placement('future', '2026-10-14'),
      ]);
      final date = DateTime.utc(2026, 10, 13);
      expect(
        reportingFollowUpGroups(plan, {
          a.id: 'reported',
        }, date).single.assignments.length,
        2,
      );
      expect(
        reportingFollowUpGroups(plan, {
          a.id: 'reported',
          b.id: 'reported',
        }, date),
        isEmpty,
      );
    },
  );
  test('Old timing settings migrate without enabling optional follow-up', () {
    final migrated = ReminderPreferences.fromJson({
      'enabled': true,
      'hour': 8,
      'minute': 20,
      'leadDays': [3, 1, 0],
    });
    expect(migrated.enabled, isTrue);
    expect([migrated.hour, migrated.minute], [8, 20]);
    expect(migrated.followUpEnabled, isFalse);
    expect(migrated.toJson().containsKey('leadDays'), isFalse);
  });
}
