import 'models.dart';

enum StudentFilter {
  all('All students'),
  between('Between rotations'),
  deployingSoon('Deploying within 7 days'),
  longGap('Long gaps'),
  review('Needs schedule review');

  const StudentFilter(this.label);
  final String label;
}

/// Calendar dates describe the plan, independently of arrival confirmations.
class StudentSchedule {
  StudentSchedule(Iterable<Assignment> source, DateTime date)
    : assignments = List.unmodifiable(
        source.toList()..sort((a, b) {
          final order = a.start.compareTo(b.start);
          return order == 0 ? a.rotation.compareTo(b.rotation) : order;
        }),
      ),
      today = dateOnly(date);

  final List<Assignment> assignments;
  final DateTime today;
  String get name => assignments.first.student;
  String get key => assignments.first.studentKey;
  late final List<Assignment> current = List.unmodifiable(
    assignments.where((a) => !a.start.isAfter(today) && !a.end.isBefore(today)),
  );
  late final Assignment? next = assignments
      .where((a) => !a.start.isBefore(today))
      .firstOrNull;
  late final Assignment? previous = _previous();

  Assignment? _previous() {
    final upcoming = next;
    if (upcoming == null) return null;
    Assignment? latest;
    for (final assignment in assignments) {
      if (assignment.start.isBefore(upcoming.start) &&
          (latest == null || !assignment.end.isBefore(latest.end))) {
        latest = assignment;
      }
    }
    return latest;
  }

  int? get daysUntilNext => next?.start.difference(today).inDays;
  int? get gapDays => previous == null || next == null
      ? null
      : next!.start.difference(previous!.end).inDays - 1;
  bool get between =>
      current.isEmpty &&
      previous != null &&
      next != null &&
      previous!.end.isBefore(today) &&
      next!.start.isAfter(today);
  late final bool hasOverlap = _hasOverlap();

  bool _hasOverlap() {
    DateTime? latestEnd;
    for (final a in assignments) {
      if (latestEnd != null && !a.start.isAfter(latestEnd)) return true;
      if (latestEnd == null || a.end.isAfter(latestEnd)) latestEnd = a.end;
    }
    return false;
  }

  bool matches(StudentFilter filter, int longGapDays) => switch (filter) {
    StudentFilter.all => true,
    StudentFilter.between => between,
    StudentFilter.deployingSoon => daysUntilNext != null && daysUntilNext! <= 7,
    StudentFilter.longGap => between && (gapDays ?? 0) >= longGapDays,
    StudentFilter.review => hasOverlap,
  };

  String get phase {
    if (hasOverlap) return 'Schedule overlap · review';
    if (daysUntilNext == 0) return 'Deploying today';
    if (current.isNotEmpty) return 'Within scheduled rotation';
    if (between) return 'Between scheduled rotations';
    if (next != null) return 'Before first scheduled deployment';
    return 'No further deployment scheduled';
  }
}

// Keep one calendar-day snapshot per immutable plan. Expando does not retain
// plans after they are otherwise unused, and a new day replaces the old entry.
final _scheduleCache = Expando<_DaySchedules>();

class _DaySchedules {
  const _DaySchedules(this.date, this.students);
  final DateTime date;
  final List<StudentSchedule> students;
}

List<StudentSchedule> studentSchedules(Plan plan, DateTime today) {
  final date = dateOnly(today);
  final cached = _scheduleCache[plan];
  if (cached != null && cached.date == date) return cached.students;
  final students =
      plan.assignmentsByStudent.values
          .map((assignments) => StudentSchedule(assignments, date))
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));
  final snapshot = List<StudentSchedule>.unmodifiable(students);
  _scheduleCache[plan] = _DaySchedules(date, snapshot);
  return snapshot;
}
