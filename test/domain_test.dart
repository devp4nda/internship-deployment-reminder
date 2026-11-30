import 'package:flutter_test/flutter_test.dart';
import 'package:internship_deployment_reminder/domain/models.dart';

Assignment assignment({
  String student = 'Sample Intern',
  String key = 'id:001',
  int rotation = 1,
  int startDay = 20,
  int endDay = 30,
  String hte = 'Example Centre',
}) => Assignment(
  student: student,
  studentKey: key,
  rotation: rotation,
  setting: 'Clinical',
  hte: hte,
  start: DateTime.utc(2027, 1, startDay),
  end: DateTime.utc(2027, 1, endDay),
);
Plan plan(List<Assignment> assignments, {bool demo = false}) => Plan(
  id: 'fictional-plan',
  label: 'Sample semester',
  filename: 'fictional.xlsx',
  importedAt: DateTime.utc(2026, 10, 15),
  assignments: assignments,
  demo: demo,
);

void main() {
  test(
    'Different rotations share a group, but different end dates stay separate',
    () {
      final groups = groupAssignments([
        assignment(),
        assignment(key: 'id:002', rotation: 3),
        assignment(key: 'id:003', endDay: 31),
      ]);
      expect(groups.length, 2);
      expect(groups.map((g) => g.assignments.length).toList()..sort(), [1, 2]);
    },
  );
  test(
    'A past date stays awaiting; group confirms partially and can be corrected',
    () {
      final a = assignment(), b = assignment(key: 'id:002');
      final group = DeploymentGroup([a, b]);
      final today = DateTime.utc(2027, 2, 1);
      expect(group.status({}, today), 'Awaiting confirmation');
      expect(
        group.status({a.id: '2027-01-20T00:00:00Z'}, today),
        '1 of 2 confirmed',
      );
      expect(
        group.status({a.id: 'reported', b.id: 'reported'}, today),
        'Confirmed',
      );
      expect(group.status({}, today), 'Awaiting confirmation');
    },
  );
  test(
    'Revision carries exact assignments only, preserving old timestamps',
    () {
      final a = assignment(), changed = assignment(endDay: 31);
      final diff = PlanDiff(plan([a]), plan([changed]), {
        a.id: '2027-01-20T00:00:00Z',
      });
      expect(diff.carried, isEmpty);
      expect(diff.changedConfirmed, [a]);
      final unchanged = assignment(rotation: 2);
      expect(
        PlanDiff(plan([a]), plan([unchanged]), {
          a.id: 'timestamp',
        }).carried[a.id],
        'timestamp',
      );
      expect(
        PlanDiff(plan([a], demo: true), plan([a]), {a.id: 'timestamp'}).carried,
        isEmpty,
      );
    },
  );
  test(
    'Plan roundtrip preserves calendar dates independently of local timezone',
    () {
      final a = assignment();
      final roundtrip = Plan.fromJson(plan([a]).toJson()).assignments.single;
      expect(roundtrip.start, a.start);
      expect(roundtrip.end, a.end);
      expect(roundtrip.id, a.id);
    },
  );
  test('Manila today handles the UTC day boundary', () {
    expect(
      manilaToday(DateTime.utc(2026, 10, 14, 16)),
      DateTime.utc(2026, 10, 15),
    );
  });
}
