import 'package:internship_deployment_reminder/domain/models.dart';

Plan createSamplePlan([DateTime? today]) {
  final base = today ?? manilaToday();
  const names = [
    'Alex Sample',
    'Jamie Example',
    'Morgan Demo',
    'Casey Fictional',
  ];
  const settings = ['Clinical', 'Counseling', 'Educational', 'IO'];
  const htes = [
    'Sample Wellness Centre',
    'Example Guidance Office',
    'Demo Learning Centre',
    'Fictional Workplace',
  ];
  final assignments = <Assignment>[];
  for (var index = 0; index < names.length; index++) {
    for (var rotation = 0; rotation < 4; rotation++) {
      final start = base.add(
        Duration(days: rotation * 25 + (index < 2 ? 0 : 3)),
      );
      assignments.add(
        Assignment(
          student: names[index],
          studentKey: 'demo:$index',
          rotation: rotation + 1,
          setting: settings[rotation],
          hte: htes[rotation],
          start: start,
          end: start.add(const Duration(days: 20)),
        ),
      );
    }
  }
  return Plan(
    id: 'demo-${DateTime.now().microsecondsSinceEpoch}',
    label: 'Fictional demonstration',
    filename: 'Built-in fictional sample',
    importedAt: DateTime.now().toUtc(),
    assignments: assignments,
    demo: true,
    rules: [
      'All people and institutions in this demonstration are fictional.',
      'Demonstration plans never schedule real notifications.',
    ],
  );
}
