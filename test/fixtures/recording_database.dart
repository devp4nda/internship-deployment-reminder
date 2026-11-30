import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

typedef Row = Map<String, Object?>;

class RecordingDatabase extends Fake implements Database {
  final tables = <String, Map<String, Row>>{};
  int commits = 0;
  int? failAfter;
  bool? returnedResults;
  Map<String, Row> rows(String table) => tables.putIfAbsent(table, () => {});
  @override
  Future<List<Row>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async => rows(table).values
      .where(
        (row) =>
            where == null || row[where.split(' ').first] == whereArgs!.first,
      )
      .map(Row.of)
      .toList();
  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction) action, {
    bool? exclusive,
  }) async {
    final saved = {
      for (final table in tables.entries)
        table.key: {
          for (final row in table.value.entries) row.key: Row.of(row.value),
        },
    };
    try {
      return await action(RecordingTransaction(this));
    } catch (_) {
      tables
        ..clear()
        ..addAll(saved);
      rethrow;
    }
  }
}

class RecordingTransaction extends Fake implements Transaction {
  RecordingTransaction(this.db);
  final RecordingDatabase db;
  @override
  Batch batch() => RecordingBatch(db);
  @override
  Future<List<Row>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) => db.query(table, where: where, whereArgs: whereArgs);
}

class RecordingBatch extends Fake implements Batch {
  RecordingBatch(this.db);
  final RecordingDatabase db;
  final writes = <void Function()>[];
  @override
  void insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) {
    writes.add(() {
      final key = table == 'plans'
          ? values['id'] as String
          : table == 'preferences'
          ? values['key'] as String
          : '${values['plan_id']}|${values[table == 'culminations' ? 'group_key' : 'assignment_id']}';
      final rows = db.rows(table);
      if (conflictAlgorithm == ConflictAlgorithm.ignore &&
          rows.containsKey(key)) {
        return;
      }
      rows[key] = Row.of(values);
    });
  }

  @override
  void delete(String table, {String? where, List<Object?>? whereArgs}) {
    writes.add(() {
      if (where == null) {
        db.rows(table).clear();
      } else {
        db.rows(table).remove('${whereArgs![0]}|${whereArgs[1]}');
      }
    });
  }

  @override
  Future<List<Object?>> commit({
    bool? exclusive,
    bool? noResult,
    bool? continueOnError,
  }) async {
    db.commits++;
    db.returnedResults = noResult != true;
    for (var index = 0; index < writes.length; index++) {
      if (index == db.failAfter) throw StateError('Synthetic write failure');
      writes[index]();
    }
    return [];
  }
}
