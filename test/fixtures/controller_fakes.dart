import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:internship_deployment_reminder/data/plan_store.dart';
import 'package:internship_deployment_reminder/domain/models.dart';
import 'package:internship_deployment_reminder/domain/culmination.dart';
import 'package:internship_deployment_reminder/services/reminders.dart';

class MemoryPlanStore extends Fake implements PlanStore {
  final savedPlans = <Plan>[];
  final values = <String, String>{};
  final records = <String, String>{};
  final eventRecords = <String, Map<String, CulminationRecord>>{};
  @override
  Future<Map<String, CulminationRecord>> culminations(String planId) async =>
      Map.of(eventRecords[planId] ?? {});
  @override
  Future<void> saveCulmination(Plan plan, CulminationRecord record) async {
    eventRecords.putIfAbsent(plan.id, () => {})[record.groupKey] = record;
  }

  bool failActivation = false;
  @override
  Future<String?> value(String key) async => values[key];
  @override
  Future<void> setValue(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<List<Plan>> plans() async => List.of(savedPlans);
  @override
  Future<Map<String, String>> confirmations(String planId) async =>
      Map.of(records);
  @override
  Future<void> activate(
    Plan plan,
    Map<String, String> carried, {
    ReminderPreferences? reminders,
    Map<String, CulminationRecord> culminationRecords = const {},
  }) async {
    if (failActivation) throw StateError('Storage unavailable');
    savedPlans.add(plan);
    eventRecords[plan.id] = Map.of(culminationRecords);
    values['active_plan'] = plan.id;
    if (reminders != null) values['reminders'] = jsonEncode(reminders.toJson());
    records.addAll(carried);
  }

  @override
  Future<void> setConfirmed(
    String planId,
    Iterable<String> ids,
    bool confirmed,
  ) async {
    for (final id in ids) {
      if (confirmed) {
        records.putIfAbsent(id, () => DateTime.now().toUtc().toIso8601String());
      } else {
        records.remove(id);
      }
    }
  }

  @override
  Future<void> removeDemoPlans() async {
    if (savedPlans.any((p) => p.demo && p.id == values['active_plan'])) {
      values.remove('active_plan');
    }
    savedPlans.removeWhere((p) => p.demo);
  }

  @override
  Future<void> syncReminderProjection(Plan? plan) async {}
}

class RecordingReminders extends ReminderService {
  RecordingReminders({this.allowed = true});
  bool allowed;
  int permissionRequests = 0, schedules = 0;
  ReminderPreferences? lastPreferences;
  @override
  Future<NotificationResponse?> initialize(
    void Function(NotificationResponse) onTap,
  ) async => null;
  @override
  Future<bool> permission({bool request = false}) async {
    if (request) permissionRequests++;
    return allowed;
  }

  @override
  Future<int> reconcile(Plan? plan, ReminderPreferences preferences) async {
    schedules++;
    lastPreferences = preferences;
    if (plan == null || !preferences.enabled) return 0;
    if (!allowed) throw StateError('Notifications blocked');
    return preferences.followUpEnabled ? 2 : 1;
  }
}
