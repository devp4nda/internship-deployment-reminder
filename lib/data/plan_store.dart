import 'dart:convert';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../domain/app_backup.dart';
import '../domain/models.dart';
import '../domain/culmination.dart';

class PlanStore {
  PlanStore(this.db);
  final Database db;
  static Future<void> createCulminationTable(DatabaseExecutor db) => db.execute(
    'CREATE TABLE culminations (plan_id TEXT NOT NULL REFERENCES plans(id) ON DELETE CASCADE, group_key TEXT NOT NULL, payload TEXT NOT NULL, PRIMARY KEY(plan_id, group_key))',
  );
  static Future<PlanStore> open({
    String? databasePath,
    DatabaseFactory? factory,
  }) async {
    final options = OpenDatabaseOptions(
      version: 2,
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE plans (id TEXT PRIMARY KEY, payload TEXT NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE confirmations (plan_id TEXT NOT NULL REFERENCES plans(id) ON DELETE CASCADE, assignment_id TEXT NOT NULL, reported_at TEXT NOT NULL, PRIMARY KEY(plan_id, assignment_id))',
        );
        await db.execute(
          'CREATE TABLE preferences (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
        );
        await createCulminationTable(db);
      },
      onUpgrade: (db, oldVersion, _) async {
        if (oldVersion < 2) await createCulminationTable(db);
      },
    );
    final db = await (factory ?? databaseFactory).openDatabase(
      databasePath ?? path.join(await getDatabasesPath(), 'deployments.db'),
      options: options,
    );
    return PlanStore(db);
  }

  Future<List<Plan>> plans() async =>
      (await db.query('plans'))
          .map((row) => Plan.fromJson(jsonDecode(row['payload'] as String)))
          .toList()
        ..sort((a, b) => b.importedAt.compareTo(a.importedAt));
  Future<String?> value(String key) async {
    final rows = await db.query(
      'preferences',
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.single['value'] as String;
  }

  Future<void> setValue(String key, String value) async => db.insert(
    'preferences',
    {'key': key, 'value': value},
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
  Map<String, dynamic> _reminderProjection(
    Plan plan, [
    Map<String, CulminationRecord> records = const {},
  ]) => {
    'plan': plan.id,
    'groups': plan.groups
        .map(
          (g) => {
            'key': g.key,
            'start': day(g.placement.start),
            'end': day(g.placement.end),
            'assignments': g.assignments.map((a) => a.id).toList(),
          },
        )
        .toList(),
    'culminations': culminationActivities(plan, records)
        .map(
          (e) => {
            'key': e.key,
            'date': day(e.date),
            'confirmed': e.state == CulminationState.confirmed,
            'eligible': e.reminderEligible,
          },
        )
        .toList(),
  };

  Future<Map<String, CulminationRecord>> culminations(String planId) async => {
    for (final row in await db.query(
      'culminations',
      where: 'plan_id = ?',
      whereArgs: [planId],
    ))
      row['group_key'] as String: CulminationRecord.fromJson(
        jsonDecode(row['payload'] as String),
      ),
  };

  Future<void> saveCulmination(Plan plan, CulminationRecord record) async {
    record.validate(today: manilaToday());
    if (!plan.groupsByKey.containsKey(record.groupKey)) {
      throw StateError('Unknown deployment group.');
    }
    await db.transaction((txn) async {
      final active = await txn.query(
        'preferences',
        where: 'key = ?',
        whereArgs: ['active_plan'],
      );
      if (active.isEmpty || active.single['value'] != plan.id) {
        throw StateError('Archived plans are read only.');
      }
      final records = {
        for (final row in await txn.query(
          'culminations',
          where: 'plan_id = ?',
          whereArgs: [plan.id],
        ))
          row['group_key'] as String: CulminationRecord.fromJson(
            jsonDecode(row['payload'] as String),
          ),
      };
      records[record.groupKey] = record;
      final batch = txn.batch();
      _culmination(batch, plan.id, record);
      _preference(
        batch,
        'reminder_plan',
        jsonEncode(_reminderProjection(plan, records)),
      );
      _preference(batch, 'schedule_dirty', 'true');
      _preference(batch, 'morning_dirty', 'true');
      await batch.commit(noResult: true);
    });
  }

  void _culmination(Batch batch, String planId, CulminationRecord record) =>
      batch.insert('culminations', {
        'plan_id': planId,
        'group_key': record.groupKey,
        'payload': jsonEncode(record.toJson()),
      }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> syncReminderProjection(Plan? plan) async {
    if (plan == null || plan.demo) {
      await db.delete(
        'preferences',
        where: 'key = ?',
        whereArgs: ['reminder_plan'],
      );
    } else {
      await setValue(
        'reminder_plan',
        jsonEncode(_reminderProjection(plan, await culminations(plan.id))),
      );
    }
  }

  Future<Map<String, String>> confirmations(String planId) async => {
    for (final row in await db.query(
      'confirmations',
      where: 'plan_id = ?',
      whereArgs: [planId],
    ))
      row['assignment_id'] as String: row['reported_at'] as String,
  };
  Future<void> removeDemoPlans() async {
    await db.transaction((txn) async {
      final rows = await txn.query('plans');
      final demoIds = rows
          .where((row) {
            final payload = jsonDecode(row['payload'] as String);
            return payload is Map && payload['demo'] == true;
          })
          .map((row) => row['id'] as String)
          .toSet();
      if (demoIds.isEmpty) return;
      final active = await txn.query(
        'preferences',
        where: 'key = ?',
        whereArgs: ['active_plan'],
      );
      for (final id in demoIds) {
        await txn.delete(
          'confirmations',
          where: 'plan_id = ?',
          whereArgs: [id],
        );
        await txn.delete('plans', where: 'id = ?', whereArgs: [id]);
      }
      if (active.isNotEmpty && demoIds.contains(active.single['value'])) {
        await txn.delete(
          'preferences',
          where: 'key = ?',
          whereArgs: ['active_plan'],
        );
        await txn.insert('preferences', {
          'key': 'schedule_dirty',
          'value': 'true',
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  void _preference(Batch batch, String key, String value) => batch.insert(
    'preferences',
    {'key': key, 'value': value},
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  Future<void> activate(
    Plan plan,
    Map<String, String> carried, {
    ReminderPreferences? reminders,
    Map<String, CulminationRecord> culminationRecords = const {},
  }) async {
    await db.transaction((txn) async {
      final batch = txn.batch();
      batch.insert('plans', {
        'id': plan.id,
        'payload': jsonEncode(plan.toJson()),
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      for (final entry in carried.entries) {
        batch.insert('confirmations', {
          'plan_id': plan.id,
          'assignment_id': entry.key,
          'reported_at': entry.value,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      _preference(batch, 'active_plan', plan.id);
      for (final record in culminationRecords.values) {
        record.validate();
        if (!plan.groupsByKey.containsKey(record.groupKey)) {
          throw StateError('Invalid culmination carryover.');
        }
        _culmination(batch, plan.id, record);
      }
      if (reminders != null) {
        _preference(batch, 'reminders', jsonEncode(reminders.toJson()));
      }
      _preference(
        batch,
        'reminder_plan',
        jsonEncode(_reminderProjection(plan, culminationRecords)),
      );
      _preference(batch, 'schedule_dirty', 'true');
      await batch.commit(noResult: true);
    });
  }

  Future<void> setConfirmed(
    String planId,
    Iterable<String> assignmentIds,
    bool confirmed,
  ) async {
    final at = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final id in assignmentIds) {
        if (confirmed) {
          batch.insert('confirmations', {
            'plan_id': planId,
            'assignment_id': id,
            'reported_at': at,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        } else {
          batch.delete(
            'confirmations',
            where: 'plan_id = ? AND assignment_id = ?',
            whereArgs: [planId, id],
          );
        }
      }
      await batch.commit(noResult: true);
    });
  }

  /// Read one consistent SQLite snapshot, including archived confirmations.
  Future<AppBackup> createBackup() => db.transaction((txn) async {
    final savedPlans = (await txn.query(
      'plans',
    )).map((row) => jsonDecode(row['payload'] as String)).toList();
    final preferences = {
      for (final row in await txn.query('preferences'))
        row['key'] as String: row['value'] as String,
    };
    final records = <String, Map<String, String>>{};
    final culminationRecords = <String, List<Object?>>{};
    for (final row in await txn.query('culminations')) {
      culminationRecords
          .putIfAbsent(row['plan_id'] as String, () => [])
          .add(jsonDecode(row['payload'] as String));
    }
    for (final row in await txn.query('confirmations')) {
      records.putIfAbsent(
        row['plan_id'] as String,
        () => {},
      )[row['assignment_id'] as String] = row['reported_at'] as String;
    }
    return AppBackup.fromJson({
      'format': AppBackup.format,
      'version': AppBackup.version,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'plans': savedPlans,
      'activePlanId': preferences['active_plan'],
      'confirmations': records,
      'culminations': culminationRecords,
      'settings': {
        'reminders': preferences['reminders'] == null
            ? const ReminderPreferences().toJson()
            : ReminderPreferences.fromJson(
                jsonDecode(preferences['reminders']!),
              ).toJson(),
        'longGapDays': int.tryParse(preferences['long_gap_days'] ?? '') ?? 14,
      },
    });
  });

  /// Replace the snapshot in one transaction; a failure keeps all old records.
  Future<void> restoreBackup(AppBackup backup) => db.transaction((txn) async {
    final batch = txn.batch();
    batch.delete('confirmations');
    batch.delete('culminations');
    batch.delete('plans');
    batch.delete('preferences');
    for (final plan in backup.plans) {
      batch.insert('plans', {
        'id': plan.id,
        'payload': jsonEncode(plan.toJson()),
      });
      for (final record in (backup.culminations[plan.id] ?? {}).values) {
        _culmination(batch, plan.id, record);
      }
      for (final entry in (backup.confirmations[plan.id] ?? {}).entries) {
        batch.insert('confirmations', {
          'plan_id': plan.id,
          'assignment_id': entry.key,
          'reported_at': entry.value,
        });
      }
    }
    _preference(batch, 'reminders', jsonEncode(backup.reminders.toJson()));
    _preference(batch, 'long_gap_days', '${backup.longGapDays}');
    final active = backup.activePlan;
    if (active != null) {
      _preference(batch, 'active_plan', active.id);
      _preference(
        batch,
        'reminder_plan',
        jsonEncode(
          _reminderProjection(active, backup.culminations[active.id] ?? {}),
        ),
      );
    }
    // Recreate device alarms; never copy notification permission or snoozes.
    _preference(batch, 'restore_reminders_pending', 'true');
    _preference(batch, 'schedule_dirty', 'true');
    await batch.commit(noResult: true);
  });
}
