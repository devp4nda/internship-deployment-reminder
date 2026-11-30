import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:internship_deployment_reminder/domain/app_backup.dart';

import 'fixtures/backup_fixture.dart';

void main() {
  test(
    'Round trip preserves active/history records, timestamps and settings',
    () {
      final backup = sampleBackup();
      final restored = AppBackup.decode(backup.encode());
      expect(restored.toJson(), backup.toJson());
      expect(restored.confirmationCount, 2);
      expect(restored.activePlan!.id, 'active');
      expect(restored.reminders.followUpMinute, 30);
      expect(restored.longGapDays, 21);
      expect(
        restored.toJson().toString(),
        isNot(contains('notificationPermission')),
      );
      expect(() => restored.plans.clear(), throwsUnsupportedError);
      expect(
        () => restored.confirmations['active']!.clear(),
        throwsUnsupportedError,
      );
    },
  );
  test('Empty phone snapshot restores without an active plan', () {
    final data = backupJson()
      ..['plans'] = []
      ..['activePlanId'] = null
      ..['confirmations'] = {};
    final backup = AppBackup.fromJson(data);
    expect(backup.activePlan, isNull);
    expect(backup.confirmationCount, 0);
  });
  test('Unknown format/version and invalid JSON are rejected', () {
    for (final value in [
      null,
      [],
      {'format': 'other'},
      backupJson()..['version'] = 3,
    ]) {
      expect(() => AppBackup.fromJson(value), throwsFormatException);
    }
    expect(
      () => AppBackup.decode(Uint8List.fromList(utf8.encode('{broken'))),
      throwsFormatException,
    );
    expect(() => AppBackup.decode(Uint8List(0)), throwsFormatException);
    expect(
      () => AppBackup.decode(Uint8List(AppBackup.maxBytes + 1)),
      throwsFormatException,
    );
  });
  test(
    'Rejects orphan confirmations, missing active plans and duplicate identities',
    () {
      final cases = <Map<String, dynamic>>[
        backupJson()..['activePlanId'] = 'missing',
        backupJson()..['confirmations'] = {'missing': {}},
        backupJson()
          ..['confirmations'] = {
            'active': {'missing': '2026-10-18T00:00:00Z'},
          },
        backupJson()..['plans'][1]['id'] = 'active',
        backupJson()..['plans'][0]['demo'] = true,
      ];
      final duplicate = backupJson();
      duplicate['plans'][0]['assignments'].add(
        duplicate['plans'][0]['assignments'].first,
      );
      cases.add(duplicate);
      for (final value in cases) {
        expect(() => AppBackup.fromJson(value), throwsFormatException);
      }
    },
  );
  test(
    'Rejects invalid dates, values and timestamps instead of silently coercing them',
    () {
      for (final date in [
        '2026-02-30',
        '2026-13-01',
        '0000-01-01',
        'invalid',
      ]) {
        final data = backupJson();
        data['plans'][0]['assignments'][0]['start'] = date;
        expect(() => AppBackup.fromJson(data), throwsFormatException);
      }
      for (final change in <void Function(Map<String, dynamic>)>[
        (d) => d['plans'][0]['assignments'][0]['end'] = '2026-01-01',
        (d) => d['plans'][0]['assignments'][0]['rotation'] = 0,
        (d) => d['plans'][0]['assignments'][0]['student'] = '',
        (d) => d['plans'][0]['rules'] = [7],
        (d) => d['settings']['longGapDays'] = 91,
        (d) => d['settings']['reminders']['hour'] = 24,
        (d) => d['settings']['reminders']['minute'] = -1,
        (d) => d['settings']['reminders']['snoozeMinutes'] = 0,
        (d) => d['settings']['reminders']['enabled'] = 'true',
        (d) => d['createdAt'] = '2026-02-30T00:00:00Z',
        (d) => d['createdAt'] = '2026-10-18T24:00:00Z',
        (d) =>
            d['confirmations']['active'][backupPlan(
                  'active',
                ).assignments.single.id] =
                'not a timestamp',
      ]) {
        final data = backupJson();
        change(data);
        expect(() => AppBackup.fromJson(data), throwsFormatException);
      }
    },
  );
}
