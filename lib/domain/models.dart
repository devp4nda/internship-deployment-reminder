import 'dart:convert';

final _whitespace = RegExp(r'\s+');

String normalize(String value) =>
    value.trim().replaceAll(_whitespace, ' ').toLowerCase();

/// Stable identity shared by imports, saved confirmations, and reminders.
String deploymentGroupKey(
  String hte,
  String setting,
  DateTime start,
  DateTime end,
) => jsonEncode([normalize(hte), setting, day(start), day(end)]);
String day(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
DateTime dateOnly(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);
DateTime manilaToday([DateTime? now]) =>
    dateOnly((now ?? DateTime.now()).toUtc().add(const Duration(hours: 8)));

class Assignment {
  const Assignment({
    required this.student,
    required this.studentKey,
    required this.rotation,
    required this.setting,
    required this.hte,
    required this.start,
    required this.end,
  });
  final String student, studentKey, setting, hte;
  final int rotation;
  final DateTime start, end;
  // No roster row numbers: unchanged assignments can survive reordered workbooks.
  String get groupKey => deploymentGroupKey(hte, setting, start, end);
  String get id => jsonEncode([studentKey, groupKey]);
  Map<String, dynamic> toJson() => {
    'student': student,
    'studentKey': studentKey,
    'rotation': rotation,
    'setting': setting,
    'hte': hte,
    'start': day(start),
    'end': day(end),
  };
  factory Assignment.fromJson(Map<String, dynamic> json) => Assignment(
    student: json['student'],
    studentKey: json['studentKey'],
    rotation: json['rotation'],
    setting: json['setting'],
    hte: json['hte'],
    start: dateOnly(DateTime.parse(json['start'])),
    end: dateOnly(DateTime.parse(json['end'])),
  );
}

class DeploymentGroup {
  DeploymentGroup(Iterable<Assignment> assignments)
    : assignments = List.unmodifiable(assignments);
  final List<Assignment> assignments;
  Assignment get placement => assignments.first;
  String get key => placement.groupKey;
  int confirmedCount(Map<String, String> confirmations) =>
      assignments.where((a) => confirmations.containsKey(a.id)).length;
  String status(Map<String, String> confirmations, DateTime today) {
    final count = confirmedCount(confirmations);
    if (count == assignments.length) return 'Confirmed';
    if (count > 0) return '$count of ${assignments.length} confirmed';
    return !placement.start.isAfter(today)
        ? 'Awaiting confirmation'
        : 'Scheduled';
  }
}

List<DeploymentGroup> groupAssignments(List<Assignment> assignments) {
  final grouped = <String, List<Assignment>>{};
  for (final assignment in assignments) {
    grouped.putIfAbsent(assignment.groupKey, () => []).add(assignment);
  }
  return grouped.values.map((list) {
    list.sort((a, b) => a.student.compareTo(b.student));
    return DeploymentGroup(list);
  }).toList()..sort((a, b) {
    final order = a.placement.start.compareTo(b.placement.start);
    return order == 0 ? a.key.compareTo(b.key) : order;
  });
}

class Plan {
  Plan({
    required this.id,
    required this.label,
    required this.filename,
    required this.importedAt,
    required List<Assignment> assignments,
    List<String> rules = const [],
    this.demo = false,
  }) : assignments = List.unmodifiable(assignments),
       rules = List.unmodifiable(rules);
  final String id, label, filename;
  final DateTime importedAt;
  final List<Assignment> assignments;
  final List<String> rules;
  final bool demo;
  // A plan is a snapshot. Derived indexes can safely be reused on every tab.
  late final List<DeploymentGroup> groups = List.unmodifiable(
    groupAssignments(assignments),
  );
  late final Map<String, DeploymentGroup> groupsByKey = Map.unmodifiable({
    for (final group in groups) group.key: group,
  });
  late final Map<String, List<Assignment>> assignmentsByStudent =
      _indexStudents(assignments);
  late final List<String> institutions = List.unmodifiable(
    assignments.map((a) => a.hte).toSet().toList()..sort(),
  );
  int get studentCount => assignmentsByStudent.length;

  static Map<String, List<Assignment>> _indexStudents(
    List<Assignment> assignments,
  ) {
    final students = <String, List<Assignment>>{};
    for (final assignment in assignments) {
      students.putIfAbsent(assignment.studentKey, () => []).add(assignment);
    }
    return Map.unmodifiable({
      for (final entry in students.entries)
        entry.key: List<Assignment>.unmodifiable(entry.value),
    });
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'filename': filename,
    'importedAt': importedAt.toIso8601String(),
    'assignments': assignments.map((a) => a.toJson()).toList(),
    'rules': rules,
    'demo': demo,
  };
  factory Plan.fromJson(Map<String, dynamic> json) => Plan(
    id: json['id'],
    label: json['label'],
    filename: json['filename'],
    importedAt: DateTime.parse(json['importedAt']),
    assignments: (json['assignments'] as List)
        .map((a) => Assignment.fromJson(Map<String, dynamic>.from(a)))
        .toList(),
    rules: List<String>.from(json['rules'] ?? []),
    demo: json['demo'] ?? false,
  );
}

class Finding {
  const Finding(this.message, {this.blocking = false});
  final String message;
  final bool blocking;
}

class ImportPreview {
  const ImportPreview(this.plan, this.findings);
  final Plan plan;
  final List<Finding> findings;
  bool get canActivate =>
      plan.assignments.isNotEmpty && !findings.any((f) => f.blocking);
}

class PlanDiff {
  PlanDiff(Plan? previous, Plan next, Map<String, String> confirmations) {
    final oldIds = previous?.assignments.map((a) => a.id).toSet() ?? <String>{};
    final newIds = next.assignments.map((a) => a.id).toSet();
    added = next.assignments.where((a) => !oldIds.contains(a.id)).toList();
    removed =
        previous?.assignments.where((a) => !newIds.contains(a.id)).toList() ??
        [];
    changedConfirmed = removed
        .where((a) => confirmations.containsKey(a.id))
        .toList();
    carried = {
      for (final a in next.assignments)
        if (oldIds.contains(a.id) && confirmations.containsKey(a.id))
          a.id: confirmations[a.id]!,
    };
    // Demo confirmations must never contaminate an imported plan.
    if (previous?.demo != next.demo) carried.clear();
  }
  late final List<Assignment> added, removed, changedConfirmed;
  late final Map<String, String> carried;
}

class ReminderPreferences {
  const ReminderPreferences({
    this.enabled = false,
    this.hour = 7,
    this.minute = 0,
    this.followUpEnabled = false,
    this.followUpHour = 17,
    this.followUpMinute = 0,
    this.snoozeMinutes = 60,
    this.culminationEnabled = true,
  });
  final bool enabled;
  final int hour, minute, snoozeMinutes, followUpHour, followUpMinute;
  final bool followUpEnabled;
  final bool culminationEnabled;

  ReminderPreferences copyWith({
    bool? enabled,
    int? hour,
    int? minute,
    bool? followUpEnabled,
    bool? culminationEnabled,
    int? followUpHour,
    int? followUpMinute,
    int? snoozeMinutes,
  }) => ReminderPreferences(
    enabled: enabled ?? this.enabled,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
    followUpEnabled: followUpEnabled ?? this.followUpEnabled,
    culminationEnabled: culminationEnabled ?? this.culminationEnabled,
    followUpHour: followUpHour ?? this.followUpHour,
    followUpMinute: followUpMinute ?? this.followUpMinute,
    snoozeMinutes: snoozeMinutes ?? this.snoozeMinutes,
  );

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'hour': hour,
    'minute': minute,
    'followUpEnabled': followUpEnabled,
    'culminationEnabled': culminationEnabled,
    'followUpHour': followUpHour,
    'followUpMinute': followUpMinute,
    'snoozeMinutes': snoozeMinutes,
  };
  factory ReminderPreferences.fromJson(Map<String, dynamic> json) =>
      ReminderPreferences(
        enabled: json['enabled'] ?? false,
        hour: json['hour'] ?? 7,
        minute: json['minute'] ?? 0,
        followUpEnabled: json['followUpEnabled'] ?? false,
        culminationEnabled: json['culminationEnabled'] ?? true,
        followUpHour: json['followUpHour'] ?? 17,
        followUpMinute: json['followUpMinute'] ?? 0,
        snoozeMinutes: json['snoozeMinutes'] ?? 60,
      );
}

List<DeploymentGroup> morningSummaryGroups(Plan plan, DateTime date) {
  final today = dateOnly(date),
      tomorrow = dateOnly(date).add(const Duration(days: 1));
  return plan.groups
      .where((g) => g.placement.start == today || g.placement.start == tomorrow)
      .toList();
}

List<DeploymentGroup> reportingFollowUpGroups(
  Plan plan,
  Map<String, String> confirmations,
  DateTime date,
) => plan.groups
    .where(
      (g) =>
          !g.placement.start.isAfter(dateOnly(date)) &&
          g.confirmedCount(confirmations) < g.assignments.length,
    )
    .toList();
