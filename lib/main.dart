import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'app_controller.dart';
import 'data/plan_store.dart';
import 'data/xlsx_importer.dart';
import 'domain/models.dart';
import 'domain/student_schedule.dart';
import 'ui/design.dart';
import 'ui/culmination.dart';
import 'domain/culmination.dart';
import 'ui/home.dart';
import 'ui/students.dart';
import 'services/reminders.dart';
import 'ui/schedule.dart';
import 'ui/management.dart';

export 'ui/management.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DeploymentApp());
}

class DeploymentApp extends StatelessWidget {
  const DeploymentApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Internship Deployment Reminder',
    theme: deploymentTheme(),
    home: const AppLoader(),
  );
}

class AppLoader extends StatefulWidget {
  const AppLoader({super.key});
  @override
  State<AppLoader> createState() => _AppLoaderState();
}

class _AppLoaderState extends State<AppLoader> {
  AppController? controller;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => failed = false);
    try {
      final state = AppController(await PlanStore.open(), ReminderService());
      await state.load();
      if (mounted) setState(() => controller = state);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (controller != null) return AppShell(controller!);
    return Scaffold(
      body: Center(
        child: failed
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Could not open local storage.'),
                  TextButton(onPressed: load, child: const Text('Retry')),
                ],
              )
            : const CircularProgressIndicator(),
      ),
    );
  }
}

ImportPreview parseImport(Map<String, Object> input) => XlsxImporter().parse(
  input['bytes'] as Uint8List,
  input['filename'] as String,
);

class AppShell extends StatefulWidget {
  const AppShell(this.controller, {super.key});
  final AppController controller;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int tab = 0;
  StudentFilter studentFilter = StudentFilter.all;
  bool importing = false;
  AppController get controller => widget.controller;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    controller.addListener(update);
    if (controller.openedGroupKeys != null) tab = 1;
  }

  void update() {
    if (mounted) {
      setState(() {
        if (controller.openedGroupKeys != null) tab = 1;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !controller.busy && !importing) {
      controller.reconcile();
    }
  }

  @override
  void dispose() {
    controller.removeListener(update);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(value)));
    }
  }

  Future<void> importWorkbook() async {
    setState(() => importing = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
        withData: true,
      );
      if (picked == null || picked.files.single.bytes == null) return;
      final file = picked.files.single;
      if (file.size > 15 * 1024 * 1024) {
        message('Choose an Excel workbook smaller than 15 MB.');
        return;
      }
      final preview = await compute(parseImport, {
        'bytes': file.bytes!,
        'filename': file.name,
      });
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ImportReview(preview, controller)),
      );
    } catch (_) {
      message(
        'This workbook could not be read. Choose a valid, unencrypted .xlsx file. The active plan is intact.',
      );
    } finally {
      try {
        await FilePicker.platform.clearTemporaryFiles();
      } catch (_) {
        /* Platform cache cleanup can be retried on the next import. */
      }
      if (mounted) setState(() => importing = false);
    }
  }

  void openGroup(DeploymentGroup group) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => GroupDetails(group, controller)));
  void openCulmination(CulminationActivity event) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => CulminationScreen(
        event: event,
        controller: controller,
        onRoster: () => openGroup(event.group),
      ),
    ),
  );
  void openStudent(StudentSchedule student) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) => StudentTimeline(
          schedule: StudentSchedule(student.assignments, manilaToday()),
          plan: controller.active!,
          confirmations: controller.confirmations,
          onGroup: openGroup,
          culminationRecords: controller.culminations,
          onCulmination: openCulmination,
          longGapDays: controller.longGapDays,
        ),
      ),
    ),
  );

  void showStudents(StudentFilter filter) => setState(() {
    studentFilter = filter;
    controller.openedGroupKeys = null;
    controller.openedCulminationKeys = null;
    tab = 2;
  });

  @override
  Widget build(BuildContext context) {
    final plan = controller.active;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight:
            (tab == 0 ? 84.0 : 72.0) *
            MediaQuery.textScalerOf(
              context,
            ).scale(1).clamp(1.0, double.infinity),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [
                'Internship Deployment Reminder',
                'Practicum schedule',
                'Practicum deployments',
                'Settings & reminders',
              ][tab],
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 3),
            Text(
              tab == 3
                  ? 'Practicum deployment system'
                  : tab == 1
                  ? (plan?.label ?? 'Your deployment schedule')
                  : DateFormat('EEEE, MMM d, yyyy').format(manilaToday()),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.muted,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: tab == 3
                ? 'Refresh notification status'
                : 'Settings & reminders',
            onPressed: controller.busy
                ? null
                : () {
                    if (tab == 3) {
                      controller.reconcile();
                    } else {
                      setState(() => tab = 3);
                    }
                  },
            icon: Icon(tab == 3 ? Icons.refresh_rounded : Icons.tune_rounded),
          ),
        ],
      ),
      drawer: Drawer(
        backgroundColor: AppColors.canvas,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Internship Deployment Reminder',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
              ),
              for (var index = 0; index < 4; index++)
                ListTile(
                  selected: tab == index,
                  selectedTileColor: AppColors.mint,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  leading: Icon(
                    [
                      Icons.dashboard_outlined,
                      Icons.calendar_month_outlined,
                      Icons.school_outlined,
                      Icons.settings_outlined,
                    ][index],
                  ),
                  title: Text(
                    ['Home', 'Schedule', 'Students', 'Settings'][index],
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    setState(() {
                      tab = index;
                      controller.openedGroupKeys = null;
                      controller.openedCulminationKeys = null;
                    });
                  },
                ),
              const Divider(height: 32),
              ListTile(
                leading: const Icon(Icons.upload_file_outlined),
                title: const Text('Import / replace plan'),
                enabled: !importing && !controller.busy,
                onTap: () {
                  Navigator.pop(context);
                  importWorkbook();
                },
              ),
              ListTile(
                leading: const Icon(Icons.inventory_2_outlined),
                title: const Text('Saved-plan history'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SavedPlansScreen(controller),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
      body: ContentWidth(
        child: Column(
          children: [
            if (importing || controller.busy) const LinearProgressIndicator(),
            if (importing)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'Reading and checking your deployment plan…',
                  style: TextStyle(color: AppColors.teal),
                ),
              ),
            if (controller.reminderError != null)
              MaterialBanner(
                content: Text(controller.reminderError!),
                actions: [
                  TextButton(
                    onPressed: () => setState(() => tab = 3),
                    child: const Text('Settings'),
                  ),
                ],
              ),
            Expanded(
              child: tab == 3
                  ? SettingsPanel(controller, onImport: importWorkbook)
                  : plan == null
                  ? _welcome()
                  : switch (tab) {
                      0 => _home(plan),
                      1 => SchedulePanel(
                        plan: plan,
                        confirmations: controller.confirmations,
                        onGroup: openGroup,
                        culminationRecords: controller.culminations,
                        onCulmination: openCulmination,
                        openedCulminationKeys: controller.openedCulminationKeys,
                        openedGroupKeys: controller.openedGroupKeys,
                        clearNotificationFilter: () => setState(() {
                          controller.openedGroupKeys = null;
                          controller.openedCulminationKeys = null;
                        }),
                      ),
                      _ => StudentsPanel(
                        plan,
                        filter: studentFilter,
                        onFilterChanged: (value) => studentFilter = value,
                        longGapDays: controller.longGapDays,
                        onStudent: openStudent,
                      ),
                    },
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() {
          tab = value;
          controller.openedGroupKeys = null;
          controller.openedCulminationKeys = null;
        }),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            label: 'Schedule',
          ),
          NavigationDestination(
            icon: Icon(Icons.school_outlined),
            label: 'Students',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  Widget _welcome() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
    children: [
      const Center(child: _ImportIllustration()),
      const SizedBox(height: 20),
      const Center(child: Pill('Ready to import')),
      const SizedBox(height: 18),
      const Text(
        'No active deployment plan',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
      ),
      const SizedBox(height: 12),
      const Text(
        'Monitor student rotations, upcoming deployments, waiting gaps between placements, and reporting confirmations across partner institutions.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 15, height: 1.6, color: AppColors.muted),
      ),
      const SizedBox(height: 24),
      FilledButton.icon(
        onPressed: importing ? null : importWorkbook,
        icon: const Icon(Icons.upload_file),
        label: const Text('Import deployment plan'),
      ),
      const SizedBox(height: 24),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.info_outline, color: AppColors.teal),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'How plan import works',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Select an Excel (.xlsx) workbook with Student Rotation, Capacity Audit, Proposed Plotting, and Assumptions and Rules (or Assumptions). January Target and all other sheets are optional and are not imported. Review the findings before activating your plan.',
                style: TextStyle(height: 1.6, color: AppColors.muted),
              ),
              const Divider(height: 28),
              const Row(
                children: [
                  Icon(
                    Icons.table_view_outlined,
                    size: 20,
                    color: AppColors.teal,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Supported deployment plan · Up to 15 MB',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 18),
      const InfoPanel(
        'Local device storage: Your plan and confirmations stay on this phone. No account or cloud sync. Keep the original workbook separately; uninstalling removes saved records.',
      ),
    ],
  );
  Widget _home(Plan plan) => HomePanel(
    plan: plan,
    confirmations: controller.confirmations,
    culminationRecords: controller.culminations,
    onCulmination: openCulmination,
    onGroup: openGroup,
    onStudents: showStudents,
    longGapDays: controller.longGapDays,
  );
}

class _ImportIllustration extends StatelessWidget {
  const _ImportIllustration();
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 186,
    width: 186,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 186,
          height: 186,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xffe5eeff),
          ),
        ),
        Container(
          width: 160,
          height: 160,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xffc8efec),
          ),
        ),
        Container(
          width: 108,
          height: 130,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.line),
            boxShadow: const [
              BoxShadow(
                color: Color(0x10004340),
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.assignment_ind_outlined,
                color: AppColors.teal,
                size: 24,
              ),
              const SizedBox(height: 12),
              for (final width in [72.0, 54.0, 66.0])
                Container(
                  height: 6,
                  width: width,
                  margin: const EdgeInsets.only(bottom: 7),
                  decoration: BoxDecoration(
                    color: AppColors.pale,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              const Text(
                '.XLSX',
                style: TextStyle(
                  fontSize: 10,
                  color: AppColors.teal,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        Positioned(
          right: 24,
          bottom: 23,
          child: Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.teal,
              border: Border.all(color: Colors.white, width: 3),
            ),
            child: const Icon(
              Icons.verified_user_outlined,
              color: Colors.white,
              size: 24,
            ),
          ),
        ),
      ],
    ),
  );
}
