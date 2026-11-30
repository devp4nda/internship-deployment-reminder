import 'package:flutter/material.dart';
import '../domain/models.dart';
import '../domain/student_schedule.dart';
import 'design.dart';
import '../domain/culmination.dart';
import 'culmination.dart';
import 'schedule.dart';

String countdown(StudentSchedule schedule) {
  final days = schedule.daysUntilNext;
  if (days == null) return 'No further deployment scheduled';
  if (days == 0) return 'Deploying today';
  return 'In $days ${days == 1 ? 'day' : 'days'}';
}

String gapDescription(StudentSchedule schedule) {
  final days = schedule.gapDays;
  if (days == null) return 'First scheduled deployment';
  if (days < 0) return 'Overlapping dates · review the plan';
  if (days == 0) return 'No gap before this deployment';
  return '$days full calendar days between rotations\n'
      '${formatDate(schedule.previous!.end.add(const Duration(days: 1)))} – '
      '${formatDate(schedule.next!.start.subtract(const Duration(days: 1)))}';
}

String _initials(String name) => name
    .trim()
    .split(RegExp(r'\s+'))
    .where((part) => part.isNotEmpty)
    .take(2)
    .map((part) => part[0])
    .join();

class StudentsPanel extends StatefulWidget {
  const StudentsPanel(
    this.plan, {
    required this.onStudent,
    this.filter = StudentFilter.all,
    this.onFilterChanged,
    this.longGapDays = 14,
    this.today,
    super.key,
  });
  final Plan plan;
  final void Function(StudentSchedule) onStudent;
  final StudentFilter filter;
  final ValueChanged<StudentFilter>? onFilterChanged;
  final int longGapDays;
  final DateTime? today;
  @override
  State<StudentsPanel> createState() => _StudentsPanelState();
}

class _StudentsPanelState extends State<StudentsPanel> {
  String query = '';
  late StudentFilter filter = widget.filter;
  final filterKeys = {
    for (final value in StudentFilter.values) value: GlobalKey(),
  };
  void revealFilter() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final target = filterKeys[filter]?.currentContext;
    if (mounted && target != null) {
      Scrollable.ensureVisible(target, alignment: .5);
    }
  });
  @override
  void initState() {
    super.initState();
    revealFilter();
  }

  @override
  void didUpdateWidget(StudentsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filter != widget.filter ||
        oldWidget.plan.id != widget.plan.id) {
      filter = widget.filter;
      revealFilter();
    }
  }

  @override
  Widget build(BuildContext context) {
    final students = studentSchedules(
      widget.plan,
      widget.today ?? manilaToday(),
    );
    final normalizedQuery = normalize(query);
    final searched = students
        .where(
          (student) =>
              normalize(student.name).contains(normalizedQuery) ||
              student.assignments.any(
                (assignment) => normalize(
                  '${assignment.hte} ${displayHteName(assignment.hte)} ${assignment.setting}',
                ).contains(normalizedQuery),
              ),
        )
        .toList();
    final visible = searched
        .where((student) => student.matches(filter, widget.longGapDays))
        .toList();
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Students Directory',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -.7,
                  ),
                ),
                const SizedBox(height: 8),
                Pill(
                  widget.plan.label,
                  color: AppColors.muted,
                  background: AppColors.pale,
                ),
                const SizedBox(height: 8),
                Text(
                  '${visible.length} of ${students.length} students',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 16),
                TextField(
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    hintText: 'Search student, institution or setting',
                    prefixIcon: Icon(Icons.search, size: 22),
                    contentPadding: EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 16,
                    ),
                  ),
                  onChanged: (value) => setState(() => query = value),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: StudentFilter.values.map((value) {
                final count = searched
                    .where(
                      (student) => student.matches(value, widget.longGapDays),
                    )
                    .length;
                final label = value == StudentFilter.longGap
                    ? '${widget.longGapDays}+ day gaps'
                    : value.label;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    key: filterKeys[value],
                    label: Text('$label ($count)'),
                    selected: filter == value,
                    selectedColor: AppColors.teal,
                    backgroundColor: AppColors.pale,
                    checkmarkColor: Colors.white,
                    labelStyle: TextStyle(
                      color: filter == value ? Colors.white : AppColors.muted,
                      fontWeight: filter == value
                          ? FontWeight.w600
                          : FontWeight.w500,
                      fontSize: 12,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    onSelected: (_) {
                      setState(() => filter = value);
                      widget.onFilterChanged?.call(value);
                      revealFilter();
                    },
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate((context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: visible.isEmpty
                      ? const InfoPanel(
                          'No students match this search and filter. Try All students or another search.',
                        )
                      : Container(
                          padding: const EdgeInsets.all(14),
                          decoration: const BoxDecoration(
                            color: AppColors.pale,
                            border: Border(
                              left: BorderSide(color: AppColors.teal, width: 4),
                            ),
                            borderRadius: BorderRadius.horizontal(
                              right: Radius.circular(12),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.info_outline,
                                color: AppColors.teal,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      const TextSpan(
                                        text: 'Informational note: ',
                                        style: TextStyle(
                                          color: AppColors.teal,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      TextSpan(
                                        text:
                                            '${widget.longGapDays}+ calendar days flags a long scheduled gap between rotations. This is not an academic delay or attendance record.',
                                      ),
                                    ],
                                  ),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    height: 1.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                );
              }
              final student = visible[index - 1];
              return _StudentCard(
                student: student,
                onTap: () => widget.onStudent(student),
              );
            }, childCount: visible.length + 1),
          ),
        ),
      ],
    );
  }
}

class _StudentCard extends StatelessWidget {
  const _StudentCard({required this.student, required this.onTap});
  final StudentSchedule student;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final next = student.next;
    final deployingToday = student.daysUntilNext == 0;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 7),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: student.hasOverlap
              ? const Color(0xffffc7a9)
              : deployingToday
              ? const Color(0xff93c9c2)
              : AppColors.line,
          width: student.hasOverlap ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: student.hasOverlap
                        ? const Color(0xffffdbca)
                        : AppColors.mint,
                    foregroundColor: student.hasOverlap
                        ? AppColors.amber
                        : AppColors.teal,
                    child: Text(
                      _initials(student.name),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      student.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Pill(
                student.phase,
                color: student.hasOverlap
                    ? AppColors.amber
                    : deployingToday
                    ? AppColors.teal
                    : AppColors.muted,
                background: student.hasOverlap
                    ? const Color(0xffffdbca)
                    : deployingToday
                    ? AppColors.mint
                    : AppColors.pale,
              ),
              if (student.hasOverlap) ...[
                const SizedBox(height: 14),
                const InfoPanel(
                  'Overlapping rotation dates detected. Review the source plan before relying on this sequence.',
                  warning: true,
                ),
              ] else if ((student.gapDays ?? 0) > 0) ...[
                const SizedBox(height: 14),
                _CalendarPanel(gapDescription(student)),
              ],
              const Divider(height: 28),
              if (next != null) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      deployingToday ? 'Immediate placement' : 'Next placement',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                    SettingPill(next.setting),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  displayHteName(next.hte),
                  style: const TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Start date: ${formatDate(next.start)}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Until ${formatDate(next.end)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                const SizedBox(height: 10),
                _CountdownBadge(countdown(student)),
                if (student.gapDays != null && student.gapDays! <= 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    gapDescription(student),
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ] else ...[
                const Text(
                  'No further deployment scheduled',
                  style: TextStyle(fontWeight: FontWeight.w500, fontSize: 14),
                ),
                if (student.current.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'The current scheduled rotation is still in its date range.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                      height: 1.5,
                    ),
                  ),
                ],
              ],
              const Divider(height: 28),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'View student rotations',
                      textAlign: TextAlign.end,
                      style: const TextStyle(
                        color: AppColors.teal,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.arrow_forward,
                    size: 18,
                    color: AppColors.teal,
                  ),
                ],
              ),
              const SizedBox(height: 2),
            ],
          ),
        ),
      ),
    );
  }
}

class _CountdownBadge extends StatelessWidget {
  const _CountdownBadge(this.label, {this.light = false});
  final String label;
  final bool light;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: light ? AppColors.mint : AppColors.teal,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.timer_outlined,
          size: 14,
          color: light ? AppColors.teal : Colors.white,
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              color: light ? AppColors.teal : Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class _CalendarPanel extends StatelessWidget {
  const _CalendarPanel(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.pale,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: const Color(0xffe1e8f6)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.calendar_today_outlined,
          size: 18,
          color: AppColors.teal,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(fontSize: 12, height: 1.5),
          ),
        ),
      ],
    ),
  );
}

class StudentTimeline extends StatelessWidget {
  const StudentTimeline({
    required this.schedule,
    required this.plan,
    required this.confirmations,
    required this.onGroup,
    this.longGapDays = 14,
    this.culminationRecords = const {},
    this.onCulmination,
    super.key,
  });
  final Map<String, CulminationRecord> culminationRecords;
  final ValueChanged<CulminationActivity>? onCulmination;
  final StudentSchedule schedule;
  final Plan plan;
  final Map<String, String> confirmations;
  final void Function(DeploymentGroup) onGroup;
  final int longGapDays;

  @override
  Widget build(BuildContext context) {
    final next = schedule.next;
    final reported = schedule.assignments
        .where((a) => confirmations.containsKey(a.id))
        .length;
    final groups = plan.groupsByKey;
    DateTime? latestEnd;
    final rows = <Widget>[];
    for (final assignment in schedule.assignments) {
      if (latestEnd != null) {
        final gap = assignment.start.difference(latestEnd).inDays - 1;
        rows.add(
          _TimelineGap(
            gap: gap,
            previousEnd: latestEnd,
            start: assignment.start,
            longGapDays: longGapDays,
          ),
        );
      }
      if (latestEnd == null || assignment.end.isAfter(latestEnd)) {
        latestEnd = assignment.end;
      }
      final group = groups[assignment.groupKey];
      rows.add(
        _RotationRow(
          assignment: assignment,
          today: schedule.today,
          next: next?.id == assignment.id,
          confirmed: confirmations[assignment.id],
          onOpen: group == null ? null : () => onGroup(group),
          groupSize: group?.assignments.length ?? 0,
        ),
      );
      if (group != null) {
        final event = CulminationActivity(group, culminationRecords[group.key]);
        rows.add(
          Padding(
            padding: const EdgeInsets.only(left: 36),
            child: CulminationCard(
              event,
              onTap: onCulmination == null ? null : () => onCulmination!(event),
            ),
          ),
        );
      }
    }
    final nextGroup = next == null ? null : groups[next.groupKey];
    return Scaffold(
      appBar: AppBar(title: const Text('Student rotations')),
      body: ContentWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: AppColors.teal,
                          foregroundColor: Colors.white,
                          child: Text(
                            _initials(schedule.name),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                schedule.name,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                  height: 1.3,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                plan.label,
                                style: const TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    const Text(
                      'Current schedule state',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                    const SizedBox(height: 8),
                    Pill(
                      schedule.phase,
                      color: schedule.hasOverlap
                          ? AppColors.amber
                          : AppColors.teal,
                      background: schedule.hasOverlap
                          ? const Color(0xffffdbca)
                          : AppColors.pale,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '${schedule.assignments.length} rotations scheduled · $reported confirmed reported',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: schedule.assignments.isEmpty
                            ? 0
                            : reported / schedule.assignments.length,
                        minHeight: 8,
                        color: AppColors.teal,
                        backgroundColor: AppColors.pale,
                        semanticsLabel:
                            '$reported of ${schedule.assignments.length} reporting confirmations',
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Status reflects recorded reporting, not academic completion or fieldwork hours.',
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.5,
                        color: AppColors.muted,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: AppColors.teal, width: 1.5),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'NEXT SCHEDULED DEPLOYMENT',
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: .6,
                            fontWeight: FontWeight.w700,
                            color: AppColors.teal,
                          ),
                        ),
                        if (next != null)
                          _CountdownBadge(countdown(schedule), light: true),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (next == null) ...[
                      Text(
                        countdown(schedule),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (schedule.current.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        const Text(
                          'The current scheduled rotation is still in its date range.',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ] else ...[
                      SettingPill(next.setting),
                      const SizedBox(height: 8),
                      Text(
                        displayHteName(next.hte),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.pale,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Deployment start',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              formatDate(next.start),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Placement period',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${formatDate(next.start)} – ${formatDate(next.end)}',
                              style: const TextStyle(fontSize: 13, height: 1.5),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        gapDescription(schedule),
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: AppColors.muted,
                        ),
                      ),
                      if (nextGroup != null) ...[
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () => onGroup(nextGroup),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      'View deployment roster',
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                  SizedBox(width: 8),
                                  Icon(Icons.arrow_forward, size: 18),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            if (schedule.hasOverlap) ...[
              const SizedBox(height: 12),
              const InfoPanel(
                'This student has overlapping placement dates. Review the source plan before relying on the transition sequence.',
                warning: true,
              ),
            ],
            const SizedBox(height: 24),
            const Text(
              'Rotation timeline',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            const Text(
              'Fieldwork sequence & scheduled intervals',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.muted,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            Stack(
              children: [
                Positioned(
                  left: 13,
                  top: 20,
                  bottom: 20,
                  width: 2,
                  child: ColoredBox(color: AppColors.line),
                ),
                Column(children: rows),
              ],
            ),
            const SizedBox(height: 20),
            const InfoPanel(
              'Dates describe the deployment plan. Confirmation records that a student reported; it does not certify attendance throughout the placement or completion of required hours.',
            ),
          ],
        ),
      ),
    );
  }
}

class _TimelineGap extends StatelessWidget {
  const _TimelineGap({
    required this.gap,
    required this.previousEnd,
    required this.start,
    required this.longGapDays,
  });
  final int gap, longGapDays;
  final DateTime previousEnd, start;
  @override
  Widget build(BuildContext context) {
    final warning = gap < 0 || gap >= longGapDays;
    final message = gap < 0
        ? 'Overlapping scheduled dates · review needed'
        : gap == 0
        ? 'No gap · next rotation starts the following day'
        : '$gap-day scheduled gap · ${formatDate(previousEnd.add(const Duration(days: 1)))} – ${formatDate(start.subtract(const Duration(days: 1)))}';
    return Stack(
      children: [
        Positioned(
          left: 9,
          top: 26,
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: const Color(0xffbec9c7),
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.canvas, width: 2),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(36, 6, 0, 6),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: warning ? const Color(0xfffff8e9) : AppColors.pale,
              borderRadius: BorderRadius.circular(8),
              border: warning
                  ? const Border(
                      left: BorderSide(color: Color(0xffdb8c24), width: 3),
                    )
                  : Border.all(color: AppColors.line),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  gap < 0
                      ? Icons.warning_amber_rounded
                      : gap == 0
                      ? Icons.swap_horiz
                      : Icons.hourglass_top,
                  size: 18,
                  color: warning ? AppColors.amber : AppColors.teal,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: warning ? AppColors.amber : AppColors.muted,
                        ),
                      ),
                      if (gap >= longGapDays)
                        const Text(
                          'Long scheduled gap',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            height: 1.5,
                            color: AppColors.amber,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RotationRow extends StatelessWidget {
  const _RotationRow({
    required this.assignment,
    required this.today,
    required this.next,
    required this.confirmed,
    required this.onOpen,
    required this.groupSize,
  });
  final Assignment assignment;
  final DateTime today;
  final bool next;
  final String? confirmed;
  final VoidCallback? onOpen;
  final int groupSize;
  @override
  Widget build(BuildContext context) {
    final within =
        !assignment.start.isAfter(today) && !assignment.end.isBefore(today);
    final confirmationDate = confirmed == null
        ? null
        : DateTime.tryParse(confirmed!);
    return Stack(
      children: [
        Positioned(
          left: 0,
          top: 22,
          child: Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: confirmed != null || next
                  ? AppColors.teal
                  : const Color(0xffd3e4fe),
              border: Border.all(
                color: next ? AppColors.mint : AppColors.canvas,
                width: next ? 3 : 1,
              ),
            ),
            child: confirmed != null
                ? const Icon(Icons.check, size: 16, color: Colors.white)
                : Text(
                    '${assignment.rotation}',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1,
                      fontWeight: FontWeight.w600,
                      color: next ? Colors.white : AppColors.ink,
                    ),
                  ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 36),
          child: Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: next ? AppColors.teal : AppColors.line,
                width: next ? 1.5 : 1,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SettingPill(assignment.setting),
                      if (next)
                        const Pill(
                          'Next deployment',
                          background: Color(0xffdbfaf4),
                        ),
                      if (confirmed != null)
                        const Text(
                          'Confirmed reported',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.teal,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    displayHteName(assignment.hte),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.date_range_outlined,
                        size: 16,
                        color: next ? AppColors.teal : AppColors.muted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${formatDate(assignment.start)} – ${formatDate(assignment.end)}',
                          style: const TextStyle(fontSize: 12, height: 1.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Rotation ${assignment.rotation} · ${within
                        ? 'Within scheduled dates'
                        : assignment.start.isAfter(today)
                        ? 'Upcoming scheduled rotation'
                        : 'Past scheduled dates'}',
                    style: const TextStyle(
                      fontSize: 11,
                      height: 1.5,
                      color: AppColors.muted,
                    ),
                  ),
                  const Divider(height: 22),
                  Text(
                    confirmed != null
                        ? confirmationDate == null
                              ? 'Reporting confirmation saved'
                              : 'Confirmed reported · ${formatDate(confirmationDate.toUtc().add(const Duration(hours: 8)))}'
                        : assignment.start.isAfter(today)
                        ? 'Reporting not yet confirmed'
                        : 'Awaiting reporting confirmation',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                      height: 1.5,
                    ),
                  ),
                  if (onOpen != null) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: onOpen,
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        alignment: Alignment.centerLeft,
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(child: Text('Open deployment roster')),
                          SizedBox(width: 6),
                          Icon(Icons.arrow_forward, size: 18),
                        ],
                      ),
                    ),
                    Text(
                      '$groupSize ${groupSize == 1 ? 'student' : 'students'} in deployment group',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
