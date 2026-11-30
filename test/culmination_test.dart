import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:sqflite/sqflite.dart';
import 'package:internship_deployment_reminder/app_controller.dart';
import 'package:internship_deployment_reminder/data/plan_store.dart';
import 'package:internship_deployment_reminder/domain/app_backup.dart';
import 'package:internship_deployment_reminder/domain/culmination.dart';
import 'package:internship_deployment_reminder/domain/models.dart';
import 'fixtures/backup_fixture.dart';
import 'fixtures/controller_fakes.dart';
import 'fixtures/recording_database.dart';

Plan plan([String id = 'active', int endDay = 20, bool extraStudent = false]) {
  final source = backupPlan(id).assignments.first;
  return Plan(
    id: id,
    label: 'Synthetic culmination checks',
    filename: 'synthetic.xlsx',
    importedAt: DateTime.utc(2026, 10, 25),
    assignments: [
      for (var i = 0; i < (extraStudent ? 2 : 1); i++)
        Assignment(
          student: 'Synthetic Intern $i',
          studentKey: 'synthetic:$i',
          rotation: i + 1,
          setting: source.setting,
          hte: source.hte,
          start: source.start,
          end: DateTime.utc(2026, 11, endDay),
        ),
    ],
  );
}

CulminationRecord record(
  Plan p, {
  CulminationState state = CulminationState.confirmed,
  AttendanceIntent intent = AttendanceIntent.planning,
  AttendanceOutcome outcome = AttendanceOutcome.unknown,
}) => CulminationRecord(
  groupKey: p.groups.single.key,
  state: state,
  date: state == CulminationState.suggested ? null : p.assignments.first.end,
  intent: intent,
  outcome: outcome,
  createdAt: DateTime.utc(2026, 11, 20, 9),
  updatedAt: DateTime.utc(2026, 11, 20, 9),
);

void main() {
  test(
    'Suggestions follow groups, not rotation numbers, and do not mutate plans',
    () {
      final p = plan('active', 20, true),
          before = jsonEncode(plan('active', 20, true).toJson());
      final events = culminationActivities(p, {});
      expect(events, hasLength(1));
      expect(events.single.date, p.assignments.first.end);
      expect(events.single.state, CulminationState.suggested);
      expect(events.single.intent, AttendanceIntent.undecided);
      expect(events.single.outcome, AttendanceOutcome.unknown);
      expect(jsonEncode(p.toJson()), before);
    },
  );

  test(
    'Culminations appear only day before and on date; state exclusions apply',
    () {
      final p = plan(), date = DateTime.utc(2026, 11, 20);
      for (final offset in [-2, -1, 0, 1]) {
        expect(
          morningCulminations(p, {}, date.add(Duration(days: offset))).length,
          offset == -1 || offset == 0 ? 1 : 0,
        );
      }
      for (final r in [
        record(p, state: CulminationState.cancelled),
        record(p, intent: AttendanceIntent.declined),
        record(p, outcome: AttendanceOutcome.attended),
        record(p, outcome: AttendanceOutcome.missed),
      ]) {
        expect(morningCulminations(p, {r.groupKey: r}, date), isEmpty);
      }
      expect(morningCulminations(p, {}, date, enabled: false), isEmpty);
      final r = record(p);
      expect(
        morningCulminations(p, {r.groupKey: r}, date).single.state,
        CulminationState.confirmed,
      );
      expect(morningSummaryGroups(p, date), isEmpty); // Culmination-only day.
    },
  );

  test(
    'Moving a date leaves assignment identity, confirmations and end dates intact',
    () {
      final p = plan(), event = CulminationActivity(plan().groups.single);
      final r = event.revise(
        state: CulminationState.confirmed,
        date: DateTime.utc(2026, 11, 22),
        minutes: 600,
        intent: AttendanceIntent.planning,
        outcome: AttendanceOutcome.unknown,
        now: DateTime.utc(2026, 11, 1),
      );
      expect(
        CulminationActivity(p.groups.single, r).date,
        DateTime.utc(2026, 11, 22),
      );
      expect(p.assignments.single.end, DateTime.utc(2026, 11, 20));
      expect(
        PlanDiff(p, plan(), {p.assignments.single.id: 'original'}).carried,
        {p.assignments.single.id: 'original'},
      );
    },
  );

  test('Attendance cannot be recorded for unconfirmed or future events', () {
    final event = CulminationActivity(plan().groups.single);
    for (final state in [
      CulminationState.suggested,
      CulminationState.confirmed,
    ]) {
      expect(
        () => event.revise(
          state: state,
          date: state == CulminationState.confirmed
              ? DateTime.utc(2026, 11, 20)
              : null,
          minutes: null,
          intent: AttendanceIntent.undecided,
          outcome: AttendanceOutcome.attended,
          now: DateTime.utc(2026, 11, 19),
        ),
        throwsFormatException,
      );
    }
  });

  test(
    'Attendance reset requires explicit acknowledgement; intention is independent',
    () {
      final p = plan(), r = record(plan(), outcome: AttendanceOutcome.attended);
      final event = CulminationActivity(p.groups.single, r);
      CulminationRecord change(bool acknowledged) => event.revise(
        state: CulminationState.confirmed,
        date: DateTime.utc(2026, 11, 21),
        minutes: null,
        intent: AttendanceIntent.declined,
        outcome: AttendanceOutcome.attended,
        resetAttendance: acknowledged,
        now: DateTime.utc(2026, 11, 20, 10),
      );
      expect(() => change(false), throwsStateError);
      expect(change(true).outcome, AttendanceOutcome.unknown);
      final corrected = event.revise(
        state: event.state,
        date: event.date,
        minutes: event.minutes,
        intent: AttendanceIntent.declined,
        outcome: event.outcome,
        now: DateTime.utc(2026, 11, 20, 10),
      );
      expect(corrected.intent, AttendanceIntent.declined);
      expect(corrected.outcome, AttendanceOutcome.attended);
    },
  );

  test('Carryover requires both stable group key and identical roster', () {
    final old = plan(), r = record(plan());
    expect(
      CulminationDiff(old, plan('replacement'), {r.groupKey: r}).carried.keys,
      [r.groupKey],
    );
    for (final next in [plan('changed', 21), plan('changed', 20, true)]) {
      final diff = CulminationDiff(old, next, {r.groupKey: r});
      expect(diff.carried, isEmpty);
      expect(diff.needsReview, [r.groupKey]);
    }
  });

  test(
    'Version 1 backups restore; version 2 preserves archived events and preference',
    () {
      final old = AppBackup.fromJson(backupJson());
      expect(old.culminations, isEmpty);
      expect(old.reminders.culminationEnabled, isTrue);
      final data = old.toJson();
      final p = old.plans.first, r = recordForBackup(old.plans.first);
      data['culminations'] = {
        p.id: [r.toJson()],
      };
      (data['settings'] as Map)['reminders']['culminationEnabled'] = false;
      final restored = AppBackup.decode(AppBackup.fromJson(data).encode());
      expect(restored.toJson()['version'], 2);
      expect(restored.culminations[p.id]![r.groupKey]!.toJson(), r.toJson());
      expect(restored.reminders.culminationEnabled, isFalse);
    },
  );

  test(
    'Backups reject orphan, duplicate, invalid state/time/date culmination records',
    () {
      final data = sampleBackup().toJson(), p = sampleBackup().plans.first;
      final json = recordForBackup(p).toJson();
      for (final bad in [
        {...json, 'groupKey': 'missing'},
        {...json, 'state': 'unknown'},
        {...json, 'minutes': 1440},
        {...json, 'minutes': 2.5},
        {...json, 'date': '2026-02-30'},
        {...json, 'updatedAt': '2026-11-20T09:99:00Z'},
      ]) {
        data['culminations'] = {
          p.id: [bad],
        };
        expect(() => AppBackup.fromJson(data), throwsFormatException);
      }
      data['culminations'] = {
        p.id: [json, json],
      };
      expect(() => AppBackup.fromJson(data), throwsFormatException);
      data['culminations'] = {
        'missing': [json],
      };
      expect(() => AppBackup.fromJson(data), throwsFormatException);
    },
  );

  test(
    'Event write and projection are atomic; failed restore preserves events',
    () async {
      final db = RecordingDatabase(), p = plan();
      final store = PlanStore(db);
      await store.activate(p, {});
      final r = record(p);
      await store.saveCulmination(p, r);
      expect(
        (await store.culminations(p.id))[r.groupKey]!.state,
        CulminationState.confirmed,
      );
      final projection = jsonDecode(
        db.rows('preferences')['reminder_plan']!['value'] as String,
      );
      expect(projection['culminations'].single['date'], '2026-11-20');
      expect(projection['culminations'].single['confirmed'], isTrue);
      expect(db.rows('preferences')['morning_dirty']!['value'], 'true');
      final snapshot = await store.createBackup();
      expect(snapshot.culminationCount, 1);
      final before = jsonEncode(db.tables);
      db.failAfter = 2;
      await expectLater(store.restoreBackup(snapshot), throwsStateError);
      expect(jsonEncode(db.tables), before);
      db.failAfter = null;
      await store.activate(plan('new'), {});
      await expectLater(store.saveCulmination(p, r), throwsStateError);
      expect((await store.culminations(p.id)).length, 1);
    },
  );

  test(
    'Morning notification navigation includes culmination-only dates',
    () async {
      final p = plan();
      final store = MemoryPlanStore()
        ..savedPlans.add(p)
        ..values['active_plan'] = p.id;
      final controller = AppController(store, RecordingReminders());
      addTearDown(controller.dispose);
      await controller.refresh();
      controller.preferences = const ReminderPreferences(enabled: true);
      controller.handleNotification(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: jsonEncode({
            'plan': p.id,
            'kind': 'morning',
            'date': '2026-11-20',
          }),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.openedGroupKeys, isEmpty);
      expect(controller.openedCulminationKeys, {p.groups.single.key});
    },
  );

  test('Additive migration creates only the new table', () async {
    final db = MigrationDatabase();
    await PlanStore.createCulminationTable(db);
    expect(db.statements, hasLength(1));
    expect(db.statements.single, startsWith('CREATE TABLE culminations'));
    expect(db.statements.single, contains('PRIMARY KEY(plan_id, group_key)'));
    expect(db.statements.single, contains('ON DELETE CASCADE'));
  });

  test(
    'Opening an existing version 1 database runs the additive version 2 upgrade',
    () async {
      final db = MigrationDatabase();
      final factory = MigrationFactory(db);
      final store = await PlanStore.open(
        databasePath: 'synthetic-migration.db',
        factory: factory,
      );
      expect(store.db, same(db));
      expect(factory.openedVersion, 2);
      expect(db.statements.first, 'PRAGMA foreign_keys = ON');
      expect(
        db.statements.where((sql) => sql.startsWith('CREATE TABLE')),
        hasLength(1),
      );
      expect(
        db.statements.any(
          (sql) =>
              sql.trimLeft().startsWith('DROP') ||
              sql.trimLeft().startsWith('DELETE'),
        ),
        isFalse,
      );
    },
  );
}

CulminationRecord recordForBackup(Plan p) => CulminationRecord(
  groupKey: p.groups.single.key,
  state: CulminationState.confirmed,
  date: p.assignments.first.end,
  minutes: 600,
  intent: AttendanceIntent.planning,
  createdAt: DateTime.utc(2026, 11, 1),
  updatedAt: DateTime.utc(2026, 11, 1),
);

class MigrationDatabase extends Fake implements Database {
  final statements = <String>[];
  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {
    statements.add(sql);
  }
}

class MigrationFactory extends Fake implements DatabaseFactory {
  MigrationFactory(this.db);
  final MigrationDatabase db;
  int? openedVersion;
  @override
  Future<Database> openDatabase(
    String path, {
    OpenDatabaseOptions? options,
  }) async {
    openedVersion = options!.version;
    await options.onConfigure!(db);
    await options.onUpgrade!(db, 1, options.version!);
    return db;
  }
}
