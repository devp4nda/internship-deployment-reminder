import 'dart:isolate';
import 'package:flutter_test/flutter_test.dart';
import 'package:internship_deployment_reminder/domain/models.dart';
import 'package:internship_deployment_reminder/domain/student_schedule.dart';

Assignment rotation(String name, String start, String end, int stage) =>
    Assignment(
      student: '$name Example',
      studentKey: 'synthetic:$name',
      rotation: stage,
      setting: stage == 1 ? 'Clinical' : 'Counseling',
      hte: 'Example Centre',
      start: DateTime.parse('${start}T00:00:00Z'),
      end: DateTime.parse('${end}T00:00:00Z'),
    );
Plan sample(
  List<Assignment> assignments, {
  String id = 'sample',
  List<String> rules = const [],
}) => Plan(
  id: id,
  label: 'Synthetic semester',
  filename: 'synthetic.xlsx',
  importedAt: DateTime.utc(2026, 10, 18),
  assignments: assignments,
  rules: rules,
);
void main() {
  final first = rotation('Alpha', '2026-10-01', '2026-10-03', 1);
  final next = rotation('Alpha', '2026-10-10', '2026-10-15', 2);
  test(
    'Plan owns its source lists and protects derived rosters from edits',
    () {
      final source = [first, next], rules = ['Original synthetic rule'];
      final plan = sample(source, rules: rules);
      source.clear();
      rules.clear();
      expect(plan.studentCount, 1);
      expect(plan.assignments.length, 2);
      expect(plan.groups.length, 2);
      expect(plan.rules, ['Original synthetic rule']);
      expect(() => plan.assignments.clear(), throwsUnsupportedError);
      expect(() => plan.groups.clear(), throwsUnsupportedError);
      expect(
        () => plan.groups.first.assignments.clear(),
        throwsUnsupportedError,
      );
      expect(
        () => plan.assignmentsByStudent[first.studentKey]!.clear(),
        throwsUnsupportedError,
      );
      expect(() => plan.groupsByKey.clear(), throwsUnsupportedError);
    },
  );
  test('Indexes retain canonical identity and distinct deployment periods', () {
    final peer = rotation('Beta', '2026-10-10', '2026-10-15', 2);
    final differentEnd = rotation('Gamma', '2026-10-10', '2026-10-16', 2);
    final plan = sample([peer, next, first, differentEnd]);
    expect(
      plan.groupsByKey[next.groupKey]!.assignments.map((a) => a.studentKey),
      [next.studentKey, peer.studentKey],
    );
    expect(plan.groupsByKey[differentEnd.groupKey]!.assignments, [
      differentEnd,
    ]);
    expect(plan.studentCount, 3);
    expect(plan.institutions, ['Example Centre']);
    expect(
      first.groupKey,
      '["example centre","Clinical","2026-10-01","2026-10-03"]',
    );
    final restored = Plan.fromJson(plan.toJson());
    expect(restored.toJson(), plan.toJson());
    expect(restored.groupsByKey.keys, plan.groupsByKey.keys);
  });
  test(
    'Cached timelines update on rollover and replacement with the same plan id',
    () {
      final plan = sample([first, next]);
      final waiting = studentSchedules(plan, DateTime.utc(2026, 10, 9));
      expect(waiting.single.between, isTrue);
      expect(waiting.single.daysUntilNext, 1);
      expect(waiting.single.gapDays, 6);
      final deployment = studentSchedules(plan, DateTime.utc(2026, 10, 10, 23));
      expect(deployment.single.phase, 'Deploying today');
      expect(deployment.single.between, isFalse);
      expect(waiting.single.daysUntilNext, 1);
      final replacement = sample([
        rotation('Beta', '2026-10-20', '2026-10-25', 1),
      ]);
      expect(
        studentSchedules(replacement, DateTime.utc(2026, 10, 10)).single.name,
        'Beta Example',
      );
      expect(
        studentSchedules(plan, DateTime.utc(2026, 10, 9)).single.between,
        isTrue,
      );
      expect(() => deployment.clear(), throwsUnsupportedError);
    },
  );
  test(
    'Timeline snapshot retains nested overlap rules independently of its input',
    () {
      final outer = rotation('Alpha', '2026-10-01', '2026-10-12', 1);
      final inner = rotation('Alpha', '2026-10-02', '2026-10-03', 2);
      final future = rotation('Alpha', '2026-10-10', '2026-10-15', 3);
      final source = [future, inner, outer];
      final schedule = StudentSchedule(source, DateTime.utc(2026, 10, 8));
      source.clear();
      expect(schedule.previous, outer);
      expect(schedule.gapDays, -3);
      expect(schedule.hasOverlap, isTrue);
      expect(schedule.current, [outer]);
      expect(schedule.between, isFalse);
    },
  );
  test(
    'Preference edits retain unrelated fields and accept false and midnight',
    () {
      const original = ReminderPreferences(
        enabled: true,
        hour: 6,
        minute: 30,
        followUpEnabled: true,
        followUpHour: 18,
        followUpMinute: 15,
        snoozeMinutes: 45,
      );
      final edited = original.copyWith(
        enabled: false,
        hour: 0,
        minute: 0,
        followUpEnabled: false,
      );
      expect(edited.enabled, isFalse);
      expect(edited.followUpEnabled, isFalse);
      expect(
        [
          edited.hour,
          edited.minute,
          edited.followUpHour,
          edited.followUpMinute,
          edited.snoozeMinutes,
        ],
        [0, 0, 18, 15, 45],
      );
      expect(original.hour, 6);
      expect(
        ReminderPreferences.fromJson(edited.toJson()).toJson(),
        edited.toJson(),
      );
    },
  );
  test(
    'A fully indexed plan can return from the workbook worker isolate',
    () async {
      final result = await Isolate.run(() {
        final plan = sample([
          rotation('Isolate', '2026-10-01', '2026-10-03', 1),
        ]);
        plan.groupsByKey;
        plan.assignmentsByStudent;
        plan.institutions;
        return plan;
      });
      expect(result.groups.single.placement.student, 'Isolate Example');
      expect(result.studentCount, 1);
      expect(
        Plan.fromJson(result.toJson()).groups.single.key,
        result.groups.single.key,
      );
    },
  );
}
