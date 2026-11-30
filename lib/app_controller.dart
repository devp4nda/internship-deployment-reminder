import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'data/plan_store.dart';
import 'domain/app_backup.dart';
import 'domain/models.dart';
import 'domain/culmination.dart';
import 'services/reminders.dart';

class AppController extends ChangeNotifier {
  AppController(this.store, this.reminders);
  final PlanStore store;
  final ReminderService reminders;
  List<Plan> plans = [];
  Plan? active;
  Map<String, String> confirmations = {};
  Map<String, CulminationRecord> culminations = {};
  Set<String>? openedCulminationKeys;
  ReminderPreferences preferences = const ReminderPreferences();
  int longGapDays = 14;
  bool busy = false, notificationsAllowed = false;
  int pendingReminders = 0;
  String? reminderError;
  Set<String>? openedGroupKeys;
  Future<void>? _reconciling;

  Future<void> load() async {
    await store.removeDemoPlans();
    final savedGap = int.tryParse(await store.value('long_gap_days') ?? '');
    if (savedGap != null && savedGap >= 1 && savedGap <= 90) {
      longGapDays = savedGap;
    }
    final saved = await store.value('reminders');
    if (saved != null) {
      preferences = ReminderPreferences.fromJson(jsonDecode(saved));
    }
    await refresh();
    await store.syncReminderProjection(active);
    try {
      final launch = await reminders.initialize(handleNotification);
      await reconcile();
      if (launch != null) handleNotification(launch);
    } catch (_) {
      reminderError =
          'Reminder setup failed. Your saved plan is intact. Retry from Settings.';
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    plans = await store.plans();
    final activeId = await store.value('active_plan');
    active = plans.where((p) => p.id == activeId).firstOrNull;
    confirmations = active == null ? {} : await store.confirmations(active!.id);
    culminations = active == null ? {} : await store.culminations(active!.id);
    notifyListeners();
  }

  Future<void> activate(
    Plan plan, {
    Map<String, String> carry = const {},
  }) async {
    if (plan.demo) {
      throw ArgumentError('Only imported deployment plans can be activated.');
    }
    busy = true;
    notifyListeners();
    try {
      await _reconciling;
      final enabledPreferences = preferences.copyWith(enabled: true);
      final carriedEvents = CulminationDiff(active, plan, culminations).carried;
      await store.activate(
        plan,
        carry,
        reminders: enabledPreferences,
        culminationRecords: carriedEvents,
      );
      preferences = enabledPreferences;
      openedGroupKeys = null;
      openedCulminationKeys = null;
      await refresh();
      try {
        await reminders.permission(request: true);
      } catch (_) {
        // Reconciliation reports permission/scheduling failures without discarding the imported plan.
      }
      await reconcile();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> confirm(Iterable<Assignment> assignments, bool confirmed) async {
    if (active == null || busy) return;
    busy = true;
    notifyListeners();
    try {
      await store.setConfirmed(
        active!.id,
        assignments.map((a) => a.id),
        confirmed,
      );
      confirmations = await store.confirmations(active!.id);
      await reconcile();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> savePreferences(ReminderPreferences value) async {
    busy = true;
    notifyListeners();
    try {
      await _reconciling;
      if (value.enabled) await reminders.permission(request: true);
      await store.setValue('reminders', jsonEncode(value.toJson()));
      await store.setValue('schedule_dirty', 'true');
      await store.setValue('morning_dirty', 'true');
      preferences = value;
      await reconcile();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> saveCulmination(
    CulminationRecord record, {
    bool resetAttendance = false,
  }) async {
    if (active == null || busy) {
      throw StateError('No active plan or another operation is in progress.');
    }
    final old = culminations[record.groupKey];
    if (old != null &&
        old.outcome != AttendanceOutcome.unknown &&
        (old.state != record.state ||
            old.date != record.date ||
            old.minutes != record.minutes) &&
        (!resetAttendance || record.outcome != AttendanceOutcome.unknown)) {
      throw StateError(
        'Acknowledge clearing attendance before changing this schedule.',
      );
    }
    busy = true;
    notifyListeners();
    try {
      await _reconciling;
      await store.saveCulmination(active!, record);
      culminations = await store.culminations(active!.id);
      await reconcile();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> saveGapThreshold(int days) async {
    if (days < 1 || days > 90) throw ArgumentError.value(days);
    await store.setValue('long_gap_days', '$days');
    longGapDays = days;
    notifyListeners();
  }

  Future<AppBackup> createBackup() async {
    if (busy) throw StateError('Another operation is in progress.');
    busy = true;
    notifyListeners();
    try {
      return await store.createBackup();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> restoreBackup(AppBackup backup) async {
    if (busy) throw StateError('Another operation is in progress.');
    busy = true;
    notifyListeners();
    try {
      // An earlier refresh must finish before replacing its database snapshot.
      await _reconciling;
      await store.restoreBackup(backup);
      preferences = backup.reminders;
      longGapDays = backup.longGapDays;
      openedGroupKeys = null;
      openedCulminationKeys = null;
      await refresh();
      try {
        if (preferences.enabled) await reminders.permission(request: true);
      } catch (_) {
        // Records are restored even if this phone cannot grant notifications.
      }
      await reconcile();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> reconcile() =>
      _reconciling ??= _reconcile().whenComplete(() => _reconciling = null);
  Future<void> _reconcile() async {
    reminderError = null;
    try {
      notificationsAllowed = await reminders.permission();
      pendingReminders = await reminders.reconcile(active, preferences);
      await store.setValue('restore_reminders_pending', 'false');
      await store.setValue('schedule_dirty', 'false');
      await store.setValue('morning_dirty', 'false');
    } catch (error) {
      pendingReminders = 0;
      reminderError = notificationsAllowed
          ? 'Reminders could not be scheduled. Your saved plan is intact. Retry from Settings.'
          : 'Allow notifications in Android Settings to receive deployment reminders, then refresh their status here.';
      await store.setValue('schedule_dirty', 'true');
    }
    notifyListeners();
  }

  void handleNotification(NotificationResponse response) async {
    if (response.payload == null || response.payload!.isEmpty) return;
    try {
      final data = jsonDecode(response.payload!);
      if (active?.id != data['plan']) return;
      final plan = active!;
      openedCulminationKeys = data['kind'] == 'morning'
          ? morningCulminations(
              plan,
              culminations,
              dateOnly(DateTime.parse(data['date'] as String)),
              enabled: preferences.enabled && preferences.culminationEnabled,
            ).map((e) => e.key).toSet()
          : <String>{};
      final groups = data['kind'] == 'morning'
          ? morningSummaryGroups(
              plan,
              dateOnly(DateTime.parse(data['date'] as String)),
            )
          : data['kind'] == 'followUp'
          ? reportingFollowUpGroups(plan, confirmations, manilaToday())
          : plan.groups
                .where((g) => (data['groups'] as List? ?? []).contains(g.key))
                .toList();
      openedGroupKeys = groups.map((g) => g.key).toSet();
      if (response.actionId == 'later') {
        await reminders.snooze(response.payload!, preferences.snoozeMinutes);
        await reconcile();
      }
      notifyListeners();
    } catch (_) {
      reminderError =
          'Could not open or postpone this reminder. Open Schedule to review your groups.';
      notifyListeners();
    }
  }
}
