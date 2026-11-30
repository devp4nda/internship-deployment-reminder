import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../domain/models.dart';

class ReminderService {
  static const channel = MethodChannel('internship/deployment_reminders');
  final plugin = FlutterLocalNotificationsPlugin();

  Future<NotificationResponse?> initialize(
    void Function(NotificationResponse) onTap,
  ) async {
    await plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
      ),
      onDidReceiveNotificationResponse: onTap,
    );
    final launch = await plugin.getNotificationAppLaunchDetails();
    // Remove alarms from the previous lead-day implementation on app startup.
    await plugin.cancelAll();
    return launch?.didNotificationLaunchApp == true
        ? launch?.notificationResponse
        : null;
  }

  Future<bool> permission({bool request = false}) async {
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (request) await android?.requestNotificationsPermission();
    return await android?.areNotificationsEnabled() ?? false;
  }

  Future<int> reconcile(Plan? plan, ReminderPreferences preferences) async =>
      await channel.invokeMethod<int>('configure') ?? 0;

  Future<void> snooze(String payload, int minutes) async {
    final data = jsonDecode(payload) as Map<String, dynamic>;
    await channel.invokeMethod<int>('snooze', {
      'plan': data['plan'],
      'kind': data['kind'] ?? 'morning',
      'minutes': minutes,
    });
  }

  Future<void> test() async {
    if (!await permission(request: true)) {
      throw StateError('Notification permission was not granted.');
    }
    await plugin.show(
      900001,
      'Test notification',
      'Local reminders are allowed. No student names appear here.',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'deployment_overview',
          'Deployment overview',
          importance: Importance.defaultImportance,
          visibility: NotificationVisibility.private,
        ),
      ),
    );
  }
}
