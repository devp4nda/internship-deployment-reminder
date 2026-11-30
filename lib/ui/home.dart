import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../domain/models.dart';
import '../domain/student_schedule.dart';
import 'design.dart';
import '../domain/culmination.dart';
import 'culmination.dart';
import 'schedule.dart' show formatDate;

class HomePanel extends StatelessWidget {
  const HomePanel({
    required this.plan,
    required this.confirmations,
    required this.onGroup,
    required this.onStudents,
    this.longGapDays = 14,
    this.culminationRecords = const {},
    this.onCulmination,
    this.today,
    super.key,
  });
  final Plan plan;
  final Map<String, CulminationRecord> culminationRecords;
  final ValueChanged<CulminationActivity>? onCulmination;
  final Map<String, String> confirmations;
  final void Function(DeploymentGroup) onGroup;
  final ValueChanged<StudentFilter> onStudents;
  final int longGapDays;
  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    final date = today ?? manilaToday();
    final groups = plan.groups;
    final due = groups.where((g) => g.placement.start == date).toList();
    final next = groups
        .where(
          (g) =>
              g.placement.start.isAfter(date) &&
              !g.placement.start.isAfter(date.add(const Duration(days: 7))),
        )
        .toList();
    final awaiting = groups
        .where(
          (g) =>
              g.placement.start.isBefore(date) &&
              g.confirmedCount(confirmations) < g.assignments.length,
        )
        .toList();
    final students = studentSchedules(plan, date);
    final between = students.where((s) => s.between).length;
    final longGaps = students
        .where((s) => s.matches(StudentFilter.longGap, longGapDays))
        .length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        _PlanContext(plan),
        const Divider(height: 24),
        const Text(
          'Rotation Gap & Transition Monitoring',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.pale,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.schedule_outlined, size: 18, color: AppColors.teal),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Neutral scheduling intervals calculated from plotted dates. '
                  'They do not indicate academic delay or completion.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.6,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final tiles = [
              _MonitorTile(
                title: 'Between rotations',
                count: between,
                subtitle: 'Awaiting next start date',
                onTap: () => onStudents(StudentFilter.between),
              ),
              _MonitorTile(
                title: 'Long Gaps ($longGapDays+ Days)',
                count: longGaps,
                subtitle: 'Informational review',
                onTap: () => onStudents(StudentFilter.longGap),
              ),
            ];
            if (constraints.maxWidth < 300 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.3) {
              return Column(
                children: [tiles.first, const SizedBox(height: 12), tiles.last],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: tiles.first),
                const SizedBox(width: 12),
                Expanded(child: tiles.last),
              ],
            );
          },
        ),
        const SizedBox(height: 28),
        ..._section(
          context,
          'Deploying Today (${DateFormat('MMM d, yyyy').format(date)})',
          due,
          date: date,
          kind: _HomeCardKind.today,
          empty: 'No groups start today.',
        ),
        ..._section(
          context,
          'Upcoming Deployments (Next 7 Days)',
          next,
          date: date,
          kind: _HomeCardKind.upcoming,
          empty: 'No groups start in the next seven days.',
        ),
        ..._section(
          context,
          'Past Deployments Awaiting Confirmation',
          awaiting,
          date: date,
          kind: _HomeCardKind.awaiting,
          empty: 'No past groups need reporting confirmation.',
        ),
        const SizedBox(height: 20),
        Text(
          'Culmination Activities · Today and next 7 days',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (!culminationActivities(plan, culminationRecords).any(
          (e) =>
              e.reminderEligible &&
              !e.date.isBefore(date) &&
              !e.date.isAfter(date.add(const Duration(days: 7))),
        ))
          const InfoPanel(
            'No culmination activities to review in the next seven days.',
          ),
        for (final event
            in culminationActivities(plan, culminationRecords).where(
              (e) =>
                  e.reminderEligible &&
                  !e.date.isBefore(date) &&
                  !e.date.isAfter(date.add(const Duration(days: 7))),
            ))
          CulminationCard(
            event,
            onTap: onCulmination == null ? null : () => onCulmination!(event),
          ),
        const InfoPanel(
          'Reporting confirmation records that an intern reported to a '
          'placement. It does not establish completion of required hours.',
        ),
      ],
    );
  }

  List<Widget> _section(
    BuildContext context,
    String title,
    List<DeploymentGroup> groups, {
    required DateTime date,
    required _HomeCardKind kind,
    required String empty,
  }) => [
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (kind == _HomeCardKind.today) ...[
          const Padding(
            padding: EdgeInsets.only(top: 7),
            child: Icon(Icons.circle, size: 9, color: Color(0xff7faeab)),
          ),
          const SizedBox(width: 8),
        ],
        if (kind == _HomeCardKind.awaiting) ...[
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.warning_amber_rounded,
              size: 18,
              color: AppColors.amber,
            ),
          ),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        if (kind != _HomeCardKind.awaiting) ...[
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: kind == _HomeCardKind.today
                ? Pill(
                    '${groups.length} ${groups.length == 1 ? 'group' : 'groups'}',
                    color: AppColors.deepTeal,
                    background: AppColors.mint,
                  )
                : Text(
                    '${groups.length} ${groups.length == 1 ? 'group' : 'groups'}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
          ),
        ],
      ],
    ),
    const SizedBox(height: 10),
    if (groups.isEmpty)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(empty, style: const TextStyle(color: AppColors.muted)),
      ),
    ...groups.map(
      (group) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _HomeGroupCard(
          group: group,
          confirmations: confirmations,
          today: date,
          kind: kind,
          onTap: () => onGroup(group),
        ),
      ),
    ),
    const SizedBox(height: 20),
  ];
}

class _PlanContext extends StatelessWidget {
  const _PlanContext(this.plan);
  final Plan plan;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: LayoutBuilder(
      builder: (context, constraints) => Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Container(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.bluePale,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.event_note_outlined,
                  size: 15,
                  color: AppColors.teal,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    plan.label,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.deepTeal,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Text(
            'Imported ${DateFormat('MMM d, yyyy').format(plan.importedAt.toUtc().add(const Duration(hours: 8)))}',
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      ),
    ),
  );
}

class _MonitorTile extends StatelessWidget {
  const _MonitorTile({
    required this.title,
    required this.count,
    required this.subtitle,
    required this.onTap,
  });
  final String title, subtitle;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label:
        '$title: $count ${count == 1 ? 'student' : 'students'}. $subtitle. View students.',
    onTap: onTap,
    excludeSemantics: true,
    child: Card(
      margin: EdgeInsets.zero,
      elevation: .5,
      shadowColor: AppColors.teal.withValues(alpha: .12),
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    height: 1.5,
                    color: AppColors.muted,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text.rich(
                TextSpan(
                  text: '$count',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                    color: AppColors.teal,
                  ),
                  children: [
                    TextSpan(
                      text: count == 1 ? ' student' : ' students',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.normal,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

enum _HomeCardKind { today, upcoming, awaiting }

class _HomeGroupCard extends StatelessWidget {
  const _HomeGroupCard({
    required this.group,
    required this.confirmations,
    required this.today,
    required this.kind,
    required this.onTap,
  });
  final DeploymentGroup group;
  final Map<String, String> confirmations;
  final DateTime today;
  final _HomeCardKind kind;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final placement = group.placement;
    final count = group.confirmedCount(confirmations);
    final total = group.assignments.length;
    final pending = count < total && !placement.start.isAfter(today);
    return Card(
      margin: EdgeInsets.zero,
      elevation: .5,
      shadowColor: AppColors.teal.withValues(alpha: .12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: kind == _HomeCardKind.awaiting
              ? const Color(0xffefc9aa)
              : AppColors.line,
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      displayHteName(placement.hte),
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SettingPill(placement.setting),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (kind == _HomeCardKind.today) ...[
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 16,
                      color: AppColors.teal,
                    ),
                    const SizedBox(width: 7),
                  ],
                  Expanded(
                    child: Text(
                      '${formatDate(placement.start)} – ${formatDate(placement.end)}',
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
              if (kind == _HomeCardKind.today) ...[
                const Divider(height: 24),
                Row(
                  children: [
                    const Icon(
                      Icons.people_outline,
                      size: 18,
                      color: AppColors.muted,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        '$total ${total == 1 ? 'student' : 'students'} assigned',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.teal,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _status(pending),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: onTap,
                    icon: Icon(
                      count == total
                          ? Icons.people_outline
                          : Icons.how_to_reg_outlined,
                      size: 18,
                    ),
                    label: Text(
                      count == total ? 'View roster' : 'View roster & confirm',
                    ),
                  ),
                ),
              ] else if (kind == _HomeCardKind.awaiting) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$count of $total confirmed reported',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.amber,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${(100 * count / total).round()}%',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: count / total,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(8),
                  backgroundColor: AppColors.pale,
                  color: AppColors.teal,
                  semanticsLabel: '$count of $total reporting confirmations',
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      shape: const StadiumBorder(),
                      side: const BorderSide(color: AppColors.teal),
                    ),
                    onPressed: onTap,
                    child: const Text('Review roster'),
                  ),
                ),
              ] else ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '$total ${total == 1 ? 'student' : 'students'}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          _status(pending),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    TextButton(
                      onPressed: onTap,
                      child: const Text('View roster'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _status(bool pending) => Pill(
    group.status(confirmations, today) == 'Awaiting confirmation'
        ? 'Awaiting reporting confirmation'
        : group.status(confirmations, today),
    color: pending ? AppColors.amber : AppColors.muted,
    background: pending ? AppColors.amberPale : AppColors.pale,
  );
}
