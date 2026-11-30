import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:internship_deployment_reminder/domain/app_backup.dart';
import 'package:internship_deployment_reminder/services/backup_files.dart';
import 'fixtures/backup_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('internship/backup_crypto');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final encrypted = Uint8List.fromList([
    ...'IDRBACKUP'.codeUnits,
    1,
    ...List.filled(45, 7),
  ]);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'Exports a full snapshot to encryption; chooser receives encrypted bytes only',
    () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        final args = call.arguments as Map;
        if (call.method == 'encrypt') {
          expect(AppBackup.decode(args['bytes']).confirmationCount, 2);
          expect(args['password'], 'Synthetic password');
          return encrypted;
        }
        expect(args['bytes'], encrypted);
        expect(args.containsKey('password'), isFalse);
        expect(args['filename'], endsWith('.idrbackup'));
        return true;
      });
      expect(
        await BackupFiles().save(sampleBackup(), 'Synthetic password'),
        isTrue,
      );
      expect(calls, ['encrypt', 'save']);
    },
  );
  test('Cancelling save or choose reports cancellation', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'encrypt' ? encrypted : null,
    );
    expect(
      await BackupFiles().save(sampleBackup(), 'Synthetic password'),
      isFalse,
    );
    expect(await BackupFiles().choose(), isNull);
  });
  test(
    'Rejects unrelated files before requesting a password/decryption',
    () async {
      messenger.setMockMethodCallHandler(channel, (_) async => Uint8List(60));
      await expectLater(BackupFiles().choose(), throwsFormatException);
    },
  );
  test(
    'Opens an authenticated snapshot and still validates its schema',
    () async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => sampleBackup().encode(),
      );
      expect(
        (await BackupFiles().open(
          encrypted,
          'Synthetic password',
        )).confirmationCount,
        2,
      );
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => Uint8List.fromList([123, 125]),
      );
      await expectLater(
        BackupFiles().open(encrypted, 'Synthetic password'),
        throwsFormatException,
      );
    },
  );
  test(
    'Native authentication and document errors become actionable errors',
    () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'encrypt') return encrypted;
        throw PlatformException(code: 'synthetic_failure');
      });
      await expectLater(
        BackupFiles().open(encrypted, 'Wrong password'),
        throwsFormatException,
      );
      await expectLater(
        BackupFiles().save(sampleBackup(), 'Synthetic password'),
        throwsFormatException,
      );
      await expectLater(BackupFiles().choose(), throwsFormatException);
    },
  );
}
