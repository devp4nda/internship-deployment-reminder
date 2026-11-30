import 'package:flutter_test/flutter_test.dart';
import 'package:internship_deployment_reminder/app_controller.dart';
import 'package:internship_deployment_reminder/domain/app_backup.dart';

import 'fixtures/backup_fakes.dart';
import 'fixtures/backup_fixture.dart';
import 'fixtures/controller_fakes.dart';

void main() {
  test(
    'Restores state/history, requests phone permission and recreates reminders',
    () async {
      final store = BackupMemoryStore(), reminders = RecordingReminders();
      final controller = AppController(store, reminders);
      addTearDown(controller.dispose);
      controller.openedGroupKeys = {'old-filter'};
      await controller.restoreBackup(sampleBackup());
      expect(controller.active!.id, 'active');
      expect(controller.plans.length, 2);
      expect(controller.confirmations, sampleBackup().confirmations['active']);
      expect(controller.preferences.hour, 8);
      expect(controller.longGapDays, 21);
      expect(controller.openedGroupKeys, isNull);
      expect(reminders.permissionRequests, 1);
      expect(reminders.schedules, 1);
      expect(store.values['restore_reminders_pending'], 'false');
      expect(controller.busy, isFalse);
    },
  );
  test(
    'A rejected database restore leaves controller state and reminders unchanged',
    () async {
      final store = BackupMemoryStore(), reminders = RecordingReminders();
      final controller = AppController(store, reminders);
      addTearDown(controller.dispose);
      await controller.activate(backupPlan('original'));
      final before = controller.active;
      final schedules = reminders.schedules;
      store.failRestore = true;
      await expectLater(
        controller.restoreBackup(sampleBackup()),
        throwsStateError,
      );
      expect(controller.active, same(before));
      expect(store.values['active_plan'], 'original');
      expect(reminders.schedules, schedules);
      expect(controller.busy, isFalse);
    },
  );
  test(
    'Blocked notifications do not undo restored records; retry repairs reminder state',
    () async {
      final store = BackupMemoryStore(),
          reminders = RecordingReminders(allowed: false);
      final controller = AppController(store, reminders);
      addTearDown(controller.dispose);
      await controller.restoreBackup(sampleBackup());
      expect(controller.active!.id, 'active');
      expect(store.restores, 1);
      expect(controller.reminderError, isNotNull);
      expect(store.values['restore_reminders_pending'], 'true');
      reminders.allowed = true;
      await controller.reconcile();
      expect(controller.reminderError, isNull);
      expect(store.values['restore_reminders_pending'], 'false');
    },
  );
  test(
    'Restoring disabled reminders keeps them off, and export unlocks the UI',
    () async {
      final data = backupJson();
      data['settings']['reminders']['enabled'] = false;
      final store = BackupMemoryStore(), reminders = RecordingReminders();
      final controller = AppController(store, reminders);
      addTearDown(controller.dispose);
      await controller.restoreBackup(AppBackup.fromJson(data));
      expect(controller.preferences.enabled, isFalse);
      expect(reminders.permissionRequests, 0);
      expect(controller.pendingReminders, 0);
      await controller.createBackup();
      expect(store.exports, 1);
      expect(controller.busy, isFalse);
    },
  );
}
