import 'dart:convert';
import 'dart:typed_data';

import 'models.dart';
import 'culmination.dart';

/// A validated, portable snapshot. Device permissions and alarm state are omitted.
class AppBackup {
  AppBackup._(
    this.createdAt,
    this.plans,
    this.activePlanId,
    this.confirmations,
    this.reminders,
    this.longGapDays,
    this.culminations,
  );

  static const format = 'internship-deployment-reminder';
  static const version = 2;
  static const maxBytes = 24 * 1024 * 1024;
  final DateTime createdAt;
  final List<Plan> plans;
  final String? activePlanId;
  final Map<String, Map<String, String>> confirmations;
  final ReminderPreferences reminders;
  final int longGapDays;
  final Map<String, Map<String, CulminationRecord>> culminations;
  int get culminationCount =>
      culminations.values.fold(0, (count, rows) => count + rows.length);
  int get confirmationCount =>
      confirmations.values.fold(0, (count, records) => count + records.length);
  Plan? get activePlan => plans.where((p) => p.id == activePlanId).firstOrNull;

  factory AppBackup.decode(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > maxBytes) {
      throw const FormatException('The backup is empty or exceeds 24 MB.');
    }
    try {
      return AppBackup.fromJson(jsonDecode(utf8.decode(bytes)));
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('This backup could not be read.');
    }
  }

  factory AppBackup.fromJson(Object? value) {
    final data = _map(value);
    if (data['format'] != format) {
      throw const FormatException('Choose an Internship Deployment backup.');
    }
    if (data['version'] != 1 && data['version'] != version) {
      throw const FormatException(
        'This backup version is unsupported. Try a newer app version.',
      );
    }
    final createdAt = _instant(data['createdAt']);
    final sourcePlans = _list(data['plans']);
    if (sourcePlans.length > 250) _invalid();
    final ids = <String, Set<String>>{};
    var assignmentCount = 0;
    final plans = <Plan>[];
    for (final item in sourcePlans) {
      final p = _map(item);
      final id = _text(p['id']);
      if (ids.containsKey(id) || p['demo'] != false) _invalid();
      final assignmentIds = <String>{};
      final rows = _list(p['assignments']);
      assignmentCount += rows.length;
      if (rows.isEmpty || assignmentCount > 100000) _invalid();
      final assignments = <Assignment>[];
      for (final row in rows) {
        final a = _map(row);
        final start = _date(a['start']), end = _date(a['end']);
        if (end.isBefore(start)) _invalid();
        final assignment = Assignment(
          student: _text(a['student']),
          studentKey: _text(a['studentKey']),
          rotation: _number(a['rotation'], 1, 4),
          setting: _text(a['setting']),
          hte: _text(a['hte']),
          start: start,
          end: end,
        );
        if (!assignmentIds.add(assignment.id)) _invalid();
        assignments.add(assignment);
      }
      ids[id] = assignmentIds;
      plans.add(
        Plan(
          id: id,
          label: _text(p['label']),
          filename: _text(p['filename']),
          importedAt: _instant(p['importedAt']),
          assignments: assignments,
          rules: _list(
            p['rules'],
          ).map((r) => _text(r, allowEmpty: true)).toList(),
        ),
      );
    }
    final active = data['activePlanId'];
    if (active != null && (active is! String || !ids.containsKey(active))) {
      _invalid();
    }
    final records = <String, Map<String, String>>{};
    for (final entry in _map(data['confirmations']).entries) {
      final assignments = ids[entry.key];
      if (assignments == null) _invalid();
      final confirmations = <String, String>{};
      for (final record in _map(entry.value).entries) {
        if (!assignments.contains(record.key)) _invalid();
        // Preserve the original timestamp, rather than recording a new arrival.
        _instant(record.value);
        confirmations[record.key] = record.value as String;
      }
      records[entry.key] = Map.unmodifiable(confirmations);
    }
    final settings = _map(data['settings']);
    final prefs = _map(settings['reminders']);
    final culminationRecords = <String, Map<String, CulminationRecord>>{};
    if (data['version'] == 2) {
      for (final entry in _map(data['culminations']).entries) {
        final plan = plans.where((p) => p.id == entry.key).firstOrNull;
        if (plan == null) _invalid();
        final entries = <String, CulminationRecord>{};
        for (final item in _list(entry.value)) {
          final record = CulminationRecord.fromJson(_map(item));
          if (!plan.groupsByKey.containsKey(record.groupKey) ||
              entries.containsKey(record.groupKey)) {
            _invalid();
          }
          entries[record.groupKey] = record;
        }
        culminationRecords[entry.key] = Map.unmodifiable(entries);
      }
    }
    return AppBackup._(
      createdAt,
      List.unmodifiable(plans),
      active as String?,
      Map.unmodifiable(records),
      ReminderPreferences(
        enabled: _boolean(prefs['enabled']),
        hour: _number(prefs['hour'], 0, 23),
        minute: _number(prefs['minute'], 0, 59),
        followUpEnabled: _boolean(prefs['followUpEnabled']),
        culminationEnabled: data['version'] == 1
            ? true
            : _boolean(prefs['culminationEnabled']),
        followUpHour: _number(prefs['followUpHour'], 0, 23),
        followUpMinute: _number(prefs['followUpMinute'], 0, 59),
        snoozeMinutes: _number(prefs['snoozeMinutes'], 5, 1440),
      ),
      _number(settings['longGapDays'], 1, 90),
      Map.unmodifiable(culminationRecords),
    );
  }

  Map<String, Object?> toJson() => {
    'format': format,
    'version': version,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'plans': plans.map((p) => p.toJson()).toList(),
    'activePlanId': activePlanId,
    'confirmations': confirmations,
    'culminations': {
      for (final entry in culminations.entries)
        entry.key: entry.value.values.map((r) => r.toJson()).toList(),
    },
    'settings': {'reminders': reminders.toJson(), 'longGapDays': longGapDays},
  };

  Uint8List encode() {
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(toJson())));
    if (bytes.length > maxBytes) {
      throw const FormatException('This backup exceeds the 24 MB limit.');
    }
    return bytes;
  }
}

Never _invalid() => throw const FormatException(
  'This backup contains invalid or incomplete records. Nothing was restored.',
);
Map<String, dynamic> _map(Object? value) {
  if (value is! Map || value.keys.any((key) => key is! String)) {
    _invalid();
  }
  return Map<String, dynamic>.from(value);
}

List<dynamic> _list(Object? value) => value is List ? value : _invalid();
String _text(Object? value, {bool allowEmpty = false}) =>
    value is String &&
        value.length <= 16384 &&
        (allowEmpty || value.trim().isNotEmpty)
    ? value
    : _invalid();
int _number(Object? value, int min, int max) =>
    value is int && value >= min && value <= max ? value : _invalid();
bool _boolean(Object? value) => value is bool ? value : _invalid();
DateTime _date(Object? value) {
  if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
    _invalid();
  }
  final parsed = DateTime.tryParse(value);
  if (parsed == null || parsed.year < 1 || day(parsed) != value) _invalid();
  return dateOnly(parsed);
}

DateTime _instant(Object? value) {
  if (value is! String ||
      !RegExp(
        r'^\d{4}-\d{2}-\d{2}T([01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:\.\d{1,6})?(?:Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)$',
      ).hasMatch(value)) {
    _invalid();
  }
  _date(value.substring(0, 10));
  return DateTime.tryParse(value) ?? _invalid();
}
