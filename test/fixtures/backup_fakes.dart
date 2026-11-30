import 'dart:convert';

import 'package:internship_deployment_reminder/domain/app_backup.dart';

import 'controller_fakes.dart';
import 'backup_fixture.dart';

class BackupMemoryStore extends MemoryPlanStore {
  int restores = 0, exports = 0;
  bool failRestore = false;
  @override
  Future<AppBackup> createBackup() async {
    exports++;
    return sampleBackup();
  }

  @override
  Future<void> restoreBackup(AppBackup backup) async {
    if (failRestore) throw StateError('Synthetic storage failure');
    restores++;
    eventRecords
      ..clear()
      ..addAll({
        for (final entry in backup.culminations.entries)
          entry.key: Map.of(entry.value),
      });
    savedPlans
      ..clear()
      ..addAll(backup.plans);
    records
      ..clear()
      ..addAll(backup.confirmations[backup.activePlanId] ?? {});
    values
      ..clear()
      ..addAll({
        if (backup.activePlanId != null) 'active_plan': backup.activePlanId!,
        'reminders': jsonEncode(backup.reminders.toJson()),
        'long_gap_days': '${backup.longGapDays}',
        'restore_reminders_pending': 'true',
      });
  }
}
