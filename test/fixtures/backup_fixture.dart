import 'dart:convert';

import 'package:internship_deployment_reminder/domain/app_backup.dart';
import 'package:internship_deployment_reminder/domain/models.dart';

Plan backupPlan(String id) => Plan(
  id: id,
  label: 'Synthetic semester $id',
  filename: 'synthetic.xlsx',
  importedAt: DateTime.utc(2026, 10, 18),
  assignments: [
    Assignment(
      student: 'Synthetic Intern',
      studentKey: 'synthetic:1',
      rotation: 1,
      setting: 'Clinical',
      hte: 'Fictional Centre',
      start: DateTime.utc(2026, 11, 2),
      end: DateTime.utc(2026, 11, 20),
    ),
  ],
  rules: ['Synthetic rule for testing only.'],
);
Map<String, dynamic> backupJson() {
  final active = backupPlan('active'), archived = backupPlan('archived');
  return {
    'format': AppBackup.format,
    'version': 1,
    'createdAt': '2026-10-18T00:00:00.000Z',
    'plans': [active.toJson(), archived.toJson()],
    'activePlanId': active.id,
    'confirmations': {
      active.id: {active.assignments.single.id: '2026-10-17T01:02:03.000Z'},
      archived.id: {archived.assignments.single.id: '2026-09-17T01:02:03.000Z'},
    },
    'settings': {
      'reminders': const ReminderPreferences(
        enabled: true,
        hour: 8,
        minute: 15,
        followUpEnabled: true,
        followUpHour: 18,
        followUpMinute: 30,
        snoozeMinutes: 120,
      ).toJson(),
      'longGapDays': 21,
    },
  };
}

AppBackup sampleBackup() =>
    AppBackup.fromJson(jsonDecode(jsonEncode(backupJson())));
