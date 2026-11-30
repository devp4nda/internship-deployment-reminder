import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:internship_deployment_reminder/data/plan_store.dart';
import 'package:internship_deployment_reminder/domain/app_backup.dart';

import 'fixtures/backup_fixture.dart';
import 'fixtures/recording_database.dart';

void main() {
  test(
    'Snapshot exports history and timestamps, excluding device alarm state',
    () async {
      final db = RecordingDatabase();
      final expected = sampleBackup();
      await PlanStore(db).restoreBackup(expected);
      db.rows('preferences')['device_only_secret'] = {
        'key': 'device_only_secret',
        'value': 'not portable',
      };
      final backup = await PlanStore(db).createBackup();
      expect(
        backup.plans.map((p) => p.toJson()),
        expected.plans.map((p) => p.toJson()),
      );
      expect(backup.confirmations, expected.confirmations);
      expect(backup.reminders.toJson(), expected.reminders.toJson());
      expect(backup.longGapDays, 21);
      expect(backup.activePlanId, expected.activePlanId);
      expect(
        jsonEncode(backup.toJson()),
        isNot(contains('device_only_secret')),
      );
      expect(
        jsonEncode(backup.toJson()),
        isNot(contains('restore_reminders_pending')),
      );
    },
  );
  test(
    'Restore replaces all records together and rebuilds the active projection',
    () async {
      final db = RecordingDatabase();
      db.rows('plans')['old'] = {'id': 'old', 'payload': 'old'};
      db.rows('confirmations')['old|old'] = {'reported_at': 'old'};
      db.rows('preferences')['stale'] = {'key': 'stale', 'value': 'old'};
      final backup = sampleBackup();
      await PlanStore(db).restoreBackup(backup);
      expect(db.rows('plans').keys.toSet(), {'active', 'archived'});
      expect(db.rows('confirmations').length, 2);
      for (final plan in backup.plans) {
        final id = plan.assignments.single.id;
        expect(
          db.rows('confirmations')['${plan.id}|$id']!['reported_at'],
          backup.confirmations[plan.id]![id],
        );
      }
      expect(db.rows('preferences'), isNot(contains('stale')));
      expect(db.rows('preferences')['active_plan']!['value'], 'active');
      final projection = jsonDecode(
        db.rows('preferences')['reminder_plan']!['value'] as String,
      );
      expect(projection['plan'], 'active');
      expect(projection['groups'].single['assignments'], [
        backup.activePlan!.assignments.single.id,
      ]);
      expect(
        db.rows('preferences')['restore_reminders_pending']!['value'],
        'true',
      );
      expect(db.rows('preferences')['schedule_dirty']!['value'], 'true');
      expect(db.commits, 1);
    },
  );
  test(
    'Failed restore rolls back deletions and inserts, preserving every old record',
    () async {
      final db = RecordingDatabase();
      final store = PlanStore(db);
      await store.restoreBackup(sampleBackup());
      final before = jsonEncode(db.tables);
      db.failAfter =
          5; // Fails after old records were deleted and some new data inserted.
      await expectLater(store.restoreBackup(sampleBackup()), throwsStateError);
      expect(jsonEncode(db.tables), before);
    },
  );
  test(
    'An empty snapshot clears stale active-plan and reminder projections',
    () async {
      final db = RecordingDatabase();
      final store = PlanStore(db);
      await store.restoreBackup(sampleBackup());
      final data = backupJson()
        ..['plans'] = []
        ..['activePlanId'] = null
        ..['confirmations'] = {};
      await store.restoreBackup(AppBackup.fromJson(data));
      expect(db.rows('plans'), isEmpty);
      expect(db.rows('confirmations'), isEmpty);
      expect(db.rows('preferences').keys, isNot(contains('active_plan')));
      expect(db.rows('preferences').keys, isNot(contains('reminder_plan')));
    },
  );
}
