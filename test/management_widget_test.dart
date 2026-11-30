import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:internship_deployment_reminder/app_controller.dart';
import 'package:internship_deployment_reminder/domain/models.dart';
import 'package:internship_deployment_reminder/main.dart' show AppShell;
import 'package:internship_deployment_reminder/ui/design.dart';
import 'package:internship_deployment_reminder/ui/management.dart';
import 'package:internship_deployment_reminder/ui/schedule.dart';
import 'fixtures/controller_fakes.dart';

Plan _plan(String id, {String? label, String? institution}) => Plan(
  id: id,
  label: label ?? 'Synthetic semester $id',
  filename: 'synthetic_import_$id.xlsx',
  importedAt: DateTime.utc(2026, 10, 17),
  assignments: List.generate(
    2,
    (index) => Assignment(
      student: 'Synthetic Intern ${index + 1}',
      studentKey: 'synthetic:$index',
      rotation: 1,
      setting: 'Clinical',
      hte: institution ?? 'Example Clinical Institution $id',
      start: DateTime.utc(2026, 10, 1),
      end: DateTime.utc(2026, 10, 31),
    ),
  ),
  rules: const ['Review the synthetic placement dates before activation.'],
);

void _screen(WidgetTester tester, {bool narrow = false}) {
  tester.view.physicalSize = narrow
      ? const Size(320, 740)
      : const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _host(Widget child, {double scale = 1}) => MaterialApp(
  theme: deploymentTheme(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: Scaffold(body: child),
);

Future<void> _reveal(
  WidgetTester tester,
  Finder finder, {
  double delta = 250,
}) async {
  await tester.scrollUntilVisible(
    finder,
    delta,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 60,
  );
  await tester.pumpAndSettle();
}

Finder _activateButton() => find.ancestor(
  of: find.text('Activate reviewed plan'),
  matching: find.byWidgetPredicate((widget) => widget is FilledButton),
);

Future<void> _scrollThrough(WidgetTester tester, String screen) async {
  final vertical = find
      .byWidgetPredicate(
        (widget) =>
            widget is Scrollable &&
            axisDirectionToAxis(widget.axisDirection) == Axis.vertical,
      )
      .first;
  expect(tester.takeException(), isNull, reason: '$screen first viewport');
  for (var step = 0; step < 100; step++) {
    final position = tester.state<ScrollableState>(vertical).position;
    if (position.pixels >= position.maxScrollExtent - .5) return;
    await tester.drag(vertical, const Offset(0, -250));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '$screen scroll step $step');
  }
  fail('$screen did not reach the end after 100 scroll steps.');
}

Future<void> _openReview(
  WidgetTester tester,
  ImportPreview preview,
  AppController controller,
) async {
  await tester.pumpWidget(
    _host(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ImportReview(preview, controller),
            ),
          ),
          child: const Text('Open import review'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open import review'));
  await tester.pumpAndSettle();
}

class _HistoryStore extends MemoryPlanStore {
  final planRecords = <String, Map<String, String>>{};
  int confirmationWrites = 0;

  @override
  Future<Map<String, String>> confirmations(String planId) async =>
      Map.of(planRecords[planId] ?? {});

  @override
  Future<void> setConfirmed(
    String planId,
    Iterable<String> ids,
    bool confirmed,
  ) async {
    confirmationWrites++;
    await super.setConfirmed(planId, ids, confirmed);
  }
}

void main() {
  testWidgets(
    'Settings reflects imported defaults and saves reminder and gap changes immediately',
    (tester) async {
      _screen(tester);
      final store = MemoryPlanStore(), reminders = RecordingReminders();
      final controller = AppController(store, reminders);
      addTearDown(controller.dispose);
      await controller.activate(_plan('current'));
      await tester.pumpWidget(
        _host(SettingsPanel(controller, onImport: () {})),
      );
      await tester.pumpAndSettle();

      await _reveal(tester, find.byType(Switch).first);
      final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
      expect(switches.first.value, isTrue);
      expect(switches.last.value, isFalse);
      expect(find.text('07:00 AM'), findsOneWidget);
      expect(find.text('05:00 PM'), findsOneWidget);

      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(controller.preferences.enabled, isFalse);
      expect(tester.widget<Switch>(find.byType(Switch).last).onChanged, isNull);
      expect(jsonDecode(store.values['reminders']!)['enabled'], isFalse);

      await _reveal(tester, find.byType(Switch).first);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      await _reveal(tester, find.byType(Switch).last);
      await tester.tap(find.byType(Switch).last);
      await tester.pumpAndSettle();
      expect(controller.preferences.followUpEnabled, isTrue);
      expect(reminders.lastPreferences!.followUpEnabled, isTrue);

      await _reveal(tester, find.text('120 mins'));
      await tester.tap(find.text('120 mins'));
      await tester.pumpAndSettle();
      expect(controller.preferences.snoozeMinutes, 120);
      expect(jsonDecode(store.values['reminders']!)['snoozeMinutes'], 120);

      await _reveal(tester, find.text('21 days'));
      await tester.tap(find.text('21 days'));
      await tester.pumpAndSettle();
      expect(controller.longGapDays, 21);
      expect(store.values['long_gap_days'], '21');
      expect(controller.preferences.enabled, isTrue);
      expect(controller.preferences.hour, 7);
      expect(controller.preferences.followUpHour, 17);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Blocking workbook findings prevent activation and preserve the current plan',
    (tester) async {
      _screen(tester);
      final store = MemoryPlanStore();
      final controller = AppController(store, RecordingReminders());
      addTearDown(controller.dispose);
      final current = _plan('current');
      await controller.activate(current);
      await _openReview(
        tester,
        ImportPreview(_plan('blocked'), const [
          Finding(
            'Synthetic overlapping placement dates must be corrected.',
            blocking: true,
          ),
        ]),
        controller,
      );

      expect(find.text('Resolve workbook issues first'), findsOneWidget);
      await _reveal(tester, _activateButton());
      expect(tester.widget<FilledButton>(_activateButton()).onPressed, isNull);
      expect(
        tester
            .widget<CheckboxListTile>(find.byType(CheckboxListTile))
            .onChanged,
        isNull,
      );
      expect(store.savedPlans.map((plan) => plan.id), ['current']);
      expect(controller.active!.id, current.id);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Valid import requires an acknowledgement and a nonblank label before saving',
    (tester) async {
      _screen(tester);
      final store = MemoryPlanStore(), reminders = RecordingReminders();
      final controller = AppController(store, reminders);
      addTearDown(controller.dispose);
      await _openReview(
        tester,
        ImportPreview(_plan('reviewed'), const []),
        controller,
      );

      await _reveal(tester, _activateButton());
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isFalse,
      );
      expect(tester.widget<FilledButton>(_activateButton()).onPressed, isNull);
      await _reveal(tester, find.byType(TextField), delta: -300);
      await tester.enterText(find.byType(TextField), '   ');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await _reveal(tester, _activateButton());
      expect(tester.widget<FilledButton>(_activateButton()).onPressed, isNull);
      await _reveal(tester, find.byType(CheckboxListTile), delta: -150);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isTrue,
      );
      expect(tester.widget<FilledButton>(_activateButton()).onPressed, isNull);

      await _reveal(tester, find.byType(TextField), delta: -300);
      await tester.enterText(
        find.byType(TextField),
        '  Reviewed synthetic semester  ',
      );
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await _reveal(tester, _activateButton());
      expect(
        tester.widget<FilledButton>(_activateButton()).onPressed,
        isNotNull,
      );
      await tester.tap(_activateButton());
      await tester.pumpAndSettle();

      expect(find.text('Open import review'), findsOneWidget);
      expect(controller.active!.label, 'Reviewed synthetic semester');
      expect(store.savedPlans.single.id, 'reviewed');
      expect(controller.preferences.enabled, isTrue);
      expect(reminders.permissionRequests, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Saved plans open active and archived schedules with read-only archived reporting records',
    (tester) async {
      _screen(tester);
      final active = _plan('active'), archived = _plan('archived');
      final timestamp = DateTime.utc(2026, 10, 2, 1).toIso8601String();
      final store = _HistoryStore()
        ..savedPlans.addAll([archived, active])
        ..values['active_plan'] = active.id;
      store.planRecords[active.id] = {active.assignments.last.id: timestamp};
      store.planRecords[archived.id] = {
        archived.assignments.first.id: timestamp,
      };
      final controller = AppController(store, RecordingReminders());
      addTearDown(controller.dispose);
      await controller.refresh();
      final activeRecords = Map<String, String>.of(controller.confirmations);
      await tester.pumpWidget(_host(SavedPlansScreen(controller)));
      await tester.pumpAndSettle();

      expect(find.text('Active plan'), findsOneWidget);
      final activeCard = find
          .ancestor(of: find.text(active.label), matching: find.byType(Card))
          .first;
      final activeAction = find.descendant(
        of: activeCard,
        matching: find.text('View schedule'),
      );
      await _reveal(tester, activeAction);
      await tester.tap(activeAction);
      await tester.pumpAndSettle();
      expect(find.textContaining('Active plan · Read only'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await _reveal(tester, find.text(archived.label));
      expect(find.text('Archived'), findsOneWidget);
      final archivedCard = find
          .ancestor(of: find.text(archived.label), matching: find.byType(Card))
          .first;
      final archivedAction = find.descendant(
        of: archivedCard,
        matching: find.text('View schedule'),
      );
      await _reveal(tester, archivedAction);
      await tester.tap(archivedAction);
      await tester.pumpAndSettle();
      expect(find.textContaining('Archived plan · Read only'), findsOneWidget);
      await _reveal(tester, find.byType(GroupCard));
      final institution = find.descendant(
        of: find.byType(GroupCard),
        matching: find.text(archived.assignments.first.hte),
      );
      await tester.ensureVisible(institution);
      await tester.tap(institution);
      await tester.pumpAndSettle();

      expect(find.text('Saved deployment roster'), findsOneWidget);
      expect(find.text('1 of 2 confirmed reported'), findsOneWidget);
      expect(find.textContaining('Confirm remaining'), findsNothing);
      expect(find.text('Clear group confirmations'), findsNothing);
      await _reveal(tester, find.byType(CheckboxListTile).first);
      final rows = tester
          .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
          .toList();
      expect(rows, hasLength(2));
      expect(rows.first.value, isTrue);
      expect(rows.last.value, isFalse);
      expect(rows.every((row) => row.onChanged == null), isTrue);
      expect(store.confirmationWrites, 0);
      expect(controller.active!.id, active.id);
      expect(controller.confirmations, activeRecords);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Management screens render on narrow phones with large text', (
    tester,
  ) async {
    _screen(tester, narrow: true);
    final plan = _plan(
      'responsive',
      label: 'Synthetic semester with an intentionally long plan label',
      institution: 'Example Clinical Institution with a long institution name',
    );
    final store = MemoryPlanStore();
    final controller = AppController(store, RecordingReminders());
    addTearDown(controller.dispose);
    await controller.activate(plan);
    for (final screen in <Widget>[
      SettingsPanel(controller, onImport: () {}),
      ImportReview(
        ImportPreview(plan, const [
          Finding(
            'Synthetic capacity discrepancy needs review.',
            blocking: true,
          ),
        ]),
        controller,
      ),
      SavedPlansScreen(controller),
      GroupDetails(plan.groups.single, controller),
    ]) {
      await tester.pumpWidget(_host(screen, scale: 2));
      await tester.pumpAndSettle();
      await _scrollThrough(tester, '${screen.runtimeType}');
    }
  });

  testWidgets(
    'App shell keeps every tab usable on a narrow phone with large text',
    (tester) async {
      _screen(tester, narrow: true);
      final controller = AppController(MemoryPlanStore(), RecordingReminders());
      addTearDown(controller.dispose);
      await controller.activate(
        _plan(
          'shell',
          label: 'Synthetic semester with a long plan label for navigation',
          institution:
              'Example Institution with a long deployment location name',
        ),
      );
      await tester.pumpWidget(_host(AppShell(controller), scale: 2));
      await tester.pumpAndSettle();

      final navigation = find.byType(NavigationBar);
      for (final (index, label) in [
        'Home',
        'Schedule',
        'Students',
        'Settings',
      ].indexed) {
        final destination = find.descendant(
          of: navigation,
          matching: find.text(label),
        );
        expect(destination, findsOneWidget);
        await tester.tap(destination);
        await tester.pumpAndSettle();
        expect(tester.widget<NavigationBar>(navigation).selectedIndex, index);
        expect(find.byType(AppBar), findsOneWidget);
        await _scrollThrough(tester, 'AppShell $label');
      }
    },
  );
}
