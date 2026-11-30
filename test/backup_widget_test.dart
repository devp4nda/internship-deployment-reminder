import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:internship_deployment_reminder/app_controller.dart';
import 'package:internship_deployment_reminder/domain/app_backup.dart';
import 'package:internship_deployment_reminder/services/backup_files.dart';
import 'package:internship_deployment_reminder/ui/backup.dart';
import 'package:internship_deployment_reminder/ui/design.dart';

import 'fixtures/backup_fakes.dart';
import 'fixtures/backup_fixture.dart';
import 'fixtures/controller_fakes.dart';

class FakeBackupFiles extends BackupFiles {
  int saves = 0;
  bool badPassword = false, cancelChoose = false;
  @override
  Future<bool> save(AppBackup backup, String password) async {
    saves++;
    return true;
  }

  @override
  Future<Uint8List?> choose() async => cancelChoose ? null : Uint8List(55);
  @override
  Future<AppBackup> open(Uint8List encrypted, String password) async {
    if (badPassword) {
      throw const FormatException(
        'Incorrect password, or the backup is damaged or unsupported.',
      );
    }
    return sampleBackup();
  }
}

Future<void> reveal(WidgetTester tester, String text) async {
  await tester.scrollUntilVisible(
    find.text(text),
    250,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pump(const Duration(milliseconds: 350));
}

Future<void> unlock(WidgetTester tester) async {
  await reveal(tester, 'Choose backup');
  await tester.tap(find.text('Choose backup'));
  await tester.pump(const Duration(milliseconds: 350));
  await tester.enterText(find.byType(TextField).first, 'Synthetic password');
  tester.testTextInput.hide();
  await tester.tap(find.text('Unlock'));
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  late BackupMemoryStore store;
  late AppController controller;
  late FakeBackupFiles files;
  setUp(() {
    store = BackupMemoryStore();
    controller = AppController(store, RecordingReminders());
    files = FakeBackupFiles();
  });
  tearDown(() => controller.dispose());
  Future<void> mount(WidgetTester tester, {double scale = 1}) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: deploymentTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: BackupScreen(controller, files: files),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));
  }

  testWidgets(
    'Creation validates matching passwords and cancellation exports nothing',
    (tester) async {
      await mount(tester);
      await reveal(tester, 'Create encrypted backup');
      await tester.tap(find.text('Create encrypted backup'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.enterText(find.byType(TextField).first, 'short');
      await tester.tap(find.text('Continue'));
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        find.text('Use a password with 10–1024 characters.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byType(TextField).first,
        'Synthetic password',
      );
      await tester.enterText(find.byType(TextField).last, 'Different password');
      tester.testTextInput.hide();
      await tester.tap(find.text('Continue'));
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('The passwords do not match.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 350));
      expect(store.exports, 0);
      expect(files.saves, 0);
    },
  );
  testWidgets('A valid password saves an encrypted snapshot', (tester) async {
    await mount(tester);
    await reveal(tester, 'Create encrypted backup');
    await tester.tap(find.text('Create encrypted backup'));
    await tester.pump(const Duration(milliseconds: 350));
    for (final field
        in find
            .byType(TextField)
            .evaluate()
            .map((e) => find.byWidget(e.widget))) {
      await tester.enterText(field, 'Synthetic password');
    }
    tester.testTextInput.hide();
    await tester.tap(find.text('Continue'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(files.saves, 1);
    expect(store.exports, 1);
    await reveal(
      tester,
      'Backup saved. Keep the file and password somewhere safe.',
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('Preview requires replacement acknowledgement before restore', (
    tester,
  ) async {
    await mount(tester);
    await unlock(tester);
    await reveal(tester, 'Restore and replace records');
    final restore = find.ancestor(
      of: find.text('Restore and replace records'),
      matching: find.byWidgetPredicate((w) => w is FilledButton),
    );
    expect(tester.widget<FilledButton>(restore).onPressed, isNull);
    expect(store.restores, 0);
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.ensureVisible(restore);
    await tester.pump();
    await tester.tap(restore);
    await tester.pump(const Duration(milliseconds: 350));
    expect(store.restores, 1);
    expect(controller.active!.id, 'active');
    expect(controller.confirmations.length, 1);
    expect(controller.longGapDays, 21);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'Wrong password leaves records intact and shows no restore preview',
    (tester) async {
      files.badPassword = true;
      await mount(tester);
      await unlock(tester);
      expect(store.restores, 0);
      expect(find.text('Review backup'), findsNothing);
      await reveal(
        tester,
        'Incorrect password, or the backup is damaged or unsupported.',
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Backup screen and preview support narrow phones and large text',
    (tester) async {
      await mount(tester, scale: 2);
      await unlock(tester);
      await reveal(tester, 'Restore and replace records');
      expect(tester.takeException(), isNull);
    },
  );
}
