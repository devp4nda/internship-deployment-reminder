import 'package:flutter_test/flutter_test.dart';
import 'package:internship_deployment_reminder/domain/models.dart';
import 'package:internship_deployment_reminder/domain/student_schedule.dart';

Assignment rotation(String start, String end, {int number = 1}) => Assignment(
  student: 'Alex Sample',
  studentKey: 'fictional:alex',
  rotation: number,
  setting: number == 1 ? 'Clinical' : 'Counseling',
  hte: 'Example Institution',
  start: DateTime.parse('${start}T00:00:00Z'),
  end: DateTime.parse('${end}T00:00:00Z'),
);

void main() {
  final previous = rotation('2026-09-01', '2026-10-01');
  final next = rotation('2026-10-16', '2026-11-01', number: 2);
  test('14 full gap days are distinct from the three-day countdown', () {
    final s = StudentSchedule([next, previous], DateTime.utc(2026, 10, 13));
    expect(s.next, next);
    expect(s.previous, previous);
    expect(s.gapDays, 14);
    expect(s.daysUntilNext, 3);
    expect(s.between, isTrue);
    expect(s.matches(StudentFilter.longGap, 14), isTrue);
    expect(s.matches(StudentFilter.longGap, 15), isFalse);
    expect(s.matches(StudentFilter.deployingSoon, 14), isTrue);
  });
  test('Date-only boundaries include the last day and the deployment day', () {
    final endDay = StudentSchedule([previous, next], DateTime.utc(2026, 10, 1));
    expect(endDay.between, isFalse);
    expect(endDay.current, [previous]);
    final gapStart = StudentSchedule([
      previous,
      next,
    ], DateTime.utc(2026, 10, 2));
    expect(gapStart.between, isTrue);
    final startDay = StudentSchedule([
      previous,
      next,
    ], DateTime.utc(2026, 10, 16, 23));
    expect(startDay.daysUntilNext, 0);
    expect(startDay.between, isFalse);
    expect(startDay.phase, 'Deploying today');
    expect(
      DeploymentGroup([next]).status({}, startDay.today),
      'Awaiting confirmation',
    );
  });
  test('Adjacent rotations have zero gap and no overlap', () {
    final s = StudentSchedule([
      previous,
      rotation('2026-10-02', '2026-10-31', number: 2),
    ], DateTime.utc(2026, 10, 1));
    expect(s.gapDays, 0);
    expect(s.hasOverlap, isFalse);
    expect(s.between, isFalse);
  });
  test('Inclusive overlap and nested intervals are flagged for review', () {
    final s = StudentSchedule([
      rotation('2026-09-01', '2026-11-01'),
      rotation('2026-09-10', '2026-09-11', number: 2),
      rotation('2026-10-16', '2026-10-31', number: 3),
    ], DateTime.utc(2026, 10, 13));
    expect(s.hasOverlap, isTrue);
    expect(s.previous!.end, DateTime.utc(2026, 11, 1));
    expect(s.gapDays!, lessThan(0));
    expect(s.between, isFalse);
    expect(s.matches(StudentFilter.review, 14), isTrue);
    final sharedDay = StudentSchedule([
      previous,
      rotation('2026-10-01', '2026-10-10', number: 2),
    ], DateTime.utc(2026, 9, 30));
    expect(sharedDay.hasOverlap, isTrue);
  });
  test('Before the first and after the last are not waiting intervals', () {
    final before = StudentSchedule([next], DateTime.utc(2026, 10, 1));
    expect(before.previous, isNull);
    expect(before.gapDays, isNull);
    expect(before.between, isFalse);
    expect(before.phase, 'Before first scheduled deployment');
    final after = StudentSchedule([previous], DateTime.utc(2026, 10, 2));
    expect(after.next, isNull);
    expect(after.daysUntilNext, isNull);
    expect(after.between, isFalse);
    expect(after.phase, 'No further deployment scheduled');
  });
  test(
    'Current final rotation can have no further deployment without implying completion',
    () {
      final s = StudentSchedule([previous], DateTime.utc(2026, 9, 15));
      expect(s.current, [previous]);
      expect(s.next, isNull);
      expect(s.phase, 'Within scheduled rotation');
    },
  );
  test('Leap days and year changes count full calendar days', () {
    final leap = StudentSchedule([
      rotation('2028-02-01', '2028-02-28'),
      rotation('2028-03-01', '2028-03-31', number: 2),
    ], DateTime.utc(2028, 2, 29));
    expect(leap.gapDays, 1);
    expect(leap.daysUntilNext, 1);
    final year = StudentSchedule([
      rotation('2026-12-01', '2026-12-31'),
      rotation('2027-01-02', '2027-01-31', number: 2),
    ], DateTime.utc(2027, 1, 1));
    expect(year.gapDays, 1);
  });
}
