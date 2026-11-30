import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'fixtures/recording_database.dart';

import 'package:internship_deployment_reminder/data/plan_store.dart';
import 'package:internship_deployment_reminder/domain/models.dart';

Plan samplePlan() => Plan(
  id: 'new-plan',
  label: 'Synthetic plan',
  filename: 'synthetic.xlsx',
  importedAt: DateTime.utc(2026, 10, 18),
  assignments: [
    Assignment(
      student: 'Alpha Example',
      studentKey: 'synthetic:alpha',
      rotation: 1,
      setting: 'Clinical',
      hte: 'Example Centre',
      start: DateTime.utc(2026, 10, 20),
      end: DateTime.utc(2026, 10, 30),
    ),
  ],
);
void main() {
  test(
    'Activation saves carried timestamps, projection and settings together',
    () async {
      final db = RecordingDatabase();
      db.rows('plans')['old-plan'] = {'id': 'old-plan', 'payload': 'retained'};
      db.rows('confirmations')['old-plan|assignment'] = {
        'reported_at': 'old-original',
      };
      final plan = samplePlan();
      await PlanStore(db).activate(plan, {
        'assignment': 'carried-original',
      }, reminders: const ReminderPreferences(enabled: true));
      expect(db.rows('plans').keys, containsAll(['old-plan', plan.id]));
      expect(
        db.rows('confirmations')['old-plan|assignment']!['reported_at'],
        'old-original',
      );
      expect(
        db.rows('confirmations')['new-plan|assignment']!['reported_at'],
        'carried-original',
      );
      expect(db.rows('preferences')['active_plan']!['value'], plan.id);
      final projection = jsonDecode(
        db.rows('preferences')['reminder_plan']!['value'] as String,
      );
      expect(projection['plan'], plan.id);
      expect(projection['groups'].single['assignments'], [
        plan.assignments.single.id,
      ]);
      expect(db.rows('preferences')['schedule_dirty']!['value'], 'true');
      expect(db.commits, 1);
      expect(db.returnedResults, isFalse);
    },
  );
  test(
    'Confirm remaining preserves existing timestamps and shares one new timestamp',
    () async {
      final db = RecordingDatabase();
      db.rows('confirmations')['plan|first'] = {'reported_at': 'original'};
      final store = PlanStore(db);
      await store.setConfirmed('plan', ['first', 'second', 'third'], true);
      expect(
        db.rows('confirmations')['plan|first']!['reported_at'],
        'original',
      );
      final at = db.rows('confirmations')['plan|second']!['reported_at'];
      expect(DateTime.parse(at as String).isUtc, isTrue);
      expect(db.rows('confirmations')['plan|third']!['reported_at'], at);
      expect(db.commits, 1);
      await store.setConfirmed('plan', ['second'], true);
      expect(db.rows('confirmations')['plan|second']!['reported_at'], at);
    },
  );
  test(
    'Clear leaves other students and archived confirmations intact',
    () async {
      final db = RecordingDatabase();
      for (final key in ['active|first', 'active|second', 'archived|first']) {
        db.rows('confirmations')[key] = {'reported_at': 'original'};
      }
      await PlanStore(db).setConfirmed('active', ['first'], false);
      expect(db.rows('confirmations').keys.toSet(), {
        'active|second',
        'archived|first',
      });
    },
  );
  test(
    'Failed activation saves no partial revision or changed active plan',
    () async {
      final db = RecordingDatabase()..failAfter = 1;
      db.rows('preferences')['active_plan'] = {
        'key': 'active_plan',
        'value': 'old-plan',
      };
      await expectLater(
        PlanStore(db).activate(samplePlan(), {'assignment': 'original'}),
        throwsStateError,
      );
      expect(db.rows('plans'), isEmpty);
      expect(db.rows('confirmations'), isEmpty);
      expect(db.rows('preferences')['active_plan']!['value'], 'old-plan');
    },
  );
}
