import 'models.dart';

enum CulminationState {
  suggested('Suggested · Unconfirmed'),
  confirmed('Confirmed culmination'),
  cancelled('Cancelled / not scheduled');

  const CulminationState(this.label);
  final String label;
}

enum AttendanceIntent {
  undecided('Undecided'),
  planning('Planning to attend'),
  declined('Not attending');

  const AttendanceIntent(this.label);
  final String label;
}

enum AttendanceOutcome {
  unknown('Not recorded'),
  attended('Attended'),
  missed('Did not attend');

  const AttendanceOutcome(this.label);
  final String label;
}

/// User-entered group metadata, never an assignment identity or reporting record.
class CulminationRecord {
  const CulminationRecord({
    required this.groupKey,
    required this.createdAt,
    required this.updatedAt,
    this.state = CulminationState.suggested,
    this.date,
    this.minutes,
    this.intent = AttendanceIntent.undecided,
    this.outcome = AttendanceOutcome.unknown,
  });
  final String groupKey;
  final CulminationState state;
  final DateTime? date;
  final int? minutes;
  final AttendanceIntent intent;
  final AttendanceOutcome outcome;
  final DateTime createdAt, updatedAt;

  void validate({DateTime? today}) {
    if (groupKey.isEmpty ||
        (date != null && (date!.year < 1 || dateOnly(date!) != date)) ||
        (state == CulminationState.confirmed && date == null) ||
        (state == CulminationState.suggested &&
            (date != null || minutes != null)) ||
        (minutes != null &&
            (date == null || minutes! < 0 || minutes! > 1439)) ||
        updatedAt.isBefore(createdAt) ||
        (outcome != AttendanceOutcome.unknown &&
            (state != CulminationState.confirmed ||
                date == null ||
                date!.isAfter(manilaToday(updatedAt)) ||
                (today != null && date!.isAfter(dateOnly(today)))))) {
      throw const FormatException(
        'Invalid culmination schedule or attendance record.',
      );
    }
  }

  Map<String, Object?> toJson() => {
    'groupKey': groupKey,
    'state': state.name,
    'date': date == null ? null : day(date!),
    'minutes': minutes,
    'intent': intent.name,
    'outcome': outcome.name,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  factory CulminationRecord.fromJson(Map<String, dynamic> json) {
    DateTime? date;
    if (json['date'] != null) {
      final raw = json['date'];
      if (raw is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) {
        throw const FormatException('Invalid culmination date.');
      }
      date = DateTime.tryParse(raw);
      if (date == null || day(date) != raw) {
        throw const FormatException('Invalid culmination date.');
      }
      date = dateOnly(date);
    }
    DateTime instant(Object? value) {
      if (value is! String ||
          !RegExp(
            r'^\d{4}-\d{2}-\d{2}T([01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:\.\d{1,6})?(?:Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)$',
          ).hasMatch(value)) {
        throw const FormatException('Invalid culmination timestamp.');
      }
      final parsed = DateTime.tryParse(value);
      if (parsed == null || day(parsed) != value.substring(0, 10)) {
        throw const FormatException('Invalid culmination timestamp.');
      }
      return parsed.toUtc();
    }

    try {
      final record = CulminationRecord(
        groupKey: json['groupKey'] as String,
        state: CulminationState.values.byName(json['state'] as String),
        date: date,
        minutes: json['minutes'] as int?,
        intent: AttendanceIntent.values.byName(json['intent'] as String),
        outcome: AttendanceOutcome.values.byName(json['outcome'] as String),
        createdAt: instant(json['createdAt']),
        updatedAt: instant(json['updatedAt']),
      );
      record.validate();
      return record;
    } catch (_) {
      throw const FormatException(
        'Invalid culmination record. Nothing was restored.',
      );
    }
  }
}

class CulminationActivity {
  const CulminationActivity(this.group, [this.record]);
  final DeploymentGroup group;
  final CulminationRecord? record;
  String get key => group.key;
  DateTime get date => record?.date ?? group.placement.end;
  int? get minutes => record?.minutes;
  CulminationState get state => record?.state ?? CulminationState.suggested;
  AttendanceIntent get intent => record?.intent ?? AttendanceIntent.undecided;
  AttendanceOutcome get outcome => record?.outcome ?? AttendanceOutcome.unknown;
  bool get reminderEligible =>
      state != CulminationState.cancelled &&
      intent != AttendanceIntent.declined &&
      outcome == AttendanceOutcome.unknown;

  CulminationRecord revise({
    required CulminationState state,
    required DateTime? date,
    required int? minutes,
    required AttendanceIntent intent,
    required AttendanceOutcome outcome,
    bool resetAttendance = false,
    DateTime? now,
  }) {
    if (this.outcome != AttendanceOutcome.unknown &&
        (state != this.state || date != this.date || minutes != this.minutes) &&
        !resetAttendance) {
      throw StateError(
        'Acknowledge clearing the recorded attendance before rescheduling.',
      );
    }
    final at = (now ?? DateTime.now()).toUtc();
    final value = CulminationRecord(
      groupKey: key,
      state: state,
      date: state == CulminationState.suggested ? null : date,
      minutes: state == CulminationState.suggested ? null : minutes,
      intent: intent,
      outcome: resetAttendance ? AttendanceOutcome.unknown : outcome,
      createdAt: record?.createdAt ?? at,
      updatedAt: at,
    );
    value.validate(today: manilaToday(at));
    return value;
  }
}

List<CulminationActivity> culminationActivities(
  Plan plan,
  Map<String, CulminationRecord> records,
) =>
    [
      for (final group in plan.groups)
        CulminationActivity(group, records[group.key]),
    ]..sort((a, b) {
      final date = a.date.compareTo(b.date);
      if (date != 0) return date;
      final time = (a.minutes ?? 1440).compareTo(b.minutes ?? 1440);
      return time != 0 ? time : a.key.compareTo(b.key);
    });

List<CulminationActivity> morningCulminations(
  Plan plan,
  Map<String, CulminationRecord> records,
  DateTime date, {
  bool enabled = true,
}) {
  if (!enabled) return [];
  final today = dateOnly(date),
      tomorrow = dateOnly(date).add(const Duration(days: 1));
  return culminationActivities(plan, records)
      .where(
        (event) =>
            event.reminderEligible &&
            (event.date == today || event.date == tomorrow),
      )
      .toList();
}

class CulminationDiff {
  CulminationDiff(
    Plan? previous,
    Plan next,
    Map<String, CulminationRecord> records,
  ) {
    final oldGroups = previous?.groupsByKey ?? <String, DeploymentGroup>{};
    for (final entry in records.entries) {
      final old = oldGroups[entry.key],
          replacement = next.groupsByKey[entry.key];
      if (old != null &&
          replacement != null &&
          previous?.demo == next.demo &&
          _members(old).length == _members(replacement).length &&
          _members(old).containsAll(_members(replacement))) {
        carried[entry.key] = entry.value;
      } else {
        needsReview.add(entry.key);
      }
    }
  }
  static Set<String> _members(DeploymentGroup group) =>
      group.assignments.map((a) => a.id).toSet();
  final carried = <String, CulminationRecord>{};
  final needsReview = <String>[];
}
