import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../domain/models.dart';
import 'design.dart';
import '../domain/culmination.dart';
import 'culmination.dart';

String formatDate(DateTime date) => DateFormat('MMM d, yyyy').format(date);

class GroupCard extends StatelessWidget {
  const GroupCard(
    this.group, {
    required this.confirmations,
    required this.onTap,
    this.today,
    this.readOnly = false,
    super.key,
  });
  final DeploymentGroup group;
  final Map<String, String> confirmations;
  final VoidCallback onTap;
  final DateTime? today;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final a = group.placement;
    final count = group.confirmedCount(confirmations);
    final partial = count > 0 && count < group.assignments.length;
    final pending =
        count < group.assignments.length &&
        !a.start.isAfter(today ?? manilaToday());
    final complete = count == group.assignments.length;
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: pending
                ? const Border(
                    left: BorderSide(color: Color(0xffb45309), width: 4),
                  )
                : null,
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SettingPill(a.setting),
                  Pill(
                    group.status(confirmations, today ?? manilaToday()),
                    color: partial
                        ? const Color(0xff304f78)
                        : pending
                        ? AppColors.amber
                        : complete
                        ? AppColors.teal
                        : AppColors.muted,
                    background: partial
                        ? const Color(0xffe1ebff)
                        : pending
                        ? const Color(0xfffef3c7)
                        : complete
                        ? const Color(0xffe6f4f2)
                        : const Color(0xffe5eeff),
                  ),
                ],
              ),
              if (partial) ...[
                const SizedBox(height: 12),
                Semantics(
                  label:
                      '$count of ${group.assignments.length} reporting confirmations',
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: count / group.assignments.length,
                      minHeight: 5,
                      color: AppColors.teal,
                      backgroundColor: const Color(0xffe5eeff),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                displayHteName(a.hte),
                style: const TextStyle(
                  fontSize: 16,
                  height: 1.45,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.date_range_outlined,
                      size: 16,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      '${formatDate(a.start)} – ${formatDate(a.end)}',
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 25),
              LayoutBuilder(
                builder: (context, constraints) {
                  final stack =
                      constraints.maxWidth < 300 ||
                      MediaQuery.textScalerOf(context).scale(1) > 1.3;
                  final students = Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.people_outline,
                        size: 18,
                        color: AppColors.muted,
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          '${group.assignments.length} ${group.assignments.length == 1 ? 'student' : 'students'} assigned',
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ],
                  );
                  final action = TextButton(
                    onPressed: onTap,
                    style: TextButton.styleFrom(
                      foregroundColor: pending ? Colors.white : AppColors.teal,
                      backgroundColor: pending
                          ? AppColors.teal
                          : AppColors.pale,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      minimumSize: const Size(48, 48),
                      shape: const StadiumBorder(),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            pending && !readOnly
                                ? 'View roster & confirm'
                                : 'View roster',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          pending ? Icons.chevron_right : Icons.arrow_forward,
                          size: 18,
                        ),
                      ],
                    ),
                  );
                  if (stack) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [students, const SizedBox(height: 12), action],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: students),
                      const SizedBox(width: 12),
                      Flexible(flex: 2, child: action),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SchedulePanel extends StatefulWidget {
  const SchedulePanel({
    required this.plan,
    required this.confirmations,
    required this.onGroup,
    this.openedGroupKeys,
    this.clearNotificationFilter,
    this.readOnly = false,
    this.culminationRecords = const {},
    this.onCulmination,
    this.openedCulminationKeys,
    super.key,
  });
  final Map<String, CulminationRecord> culminationRecords;
  final ValueChanged<CulminationActivity>? onCulmination;
  final Set<String>? openedCulminationKeys;
  final Plan plan;
  final Map<String, String> confirmations;
  final void Function(DeploymentGroup) onGroup;
  final Set<String>? openedGroupKeys;
  final VoidCallback? clearNotificationFilter;
  final bool readOnly;
  @override
  State<SchedulePanel> createState() => _SchedulePanelState();
}

class _SchedulePanelState extends State<SchedulePanel> {
  bool calendar = false;
  String activityType = 'All activities',
      eventStatus = 'All culmination statuses';
  String? setting, hte;
  DateTime selected = manilaToday();
  late DateTime month = DateTime.utc(selected.year, selected.month);
  @override
  void didUpdateWidget(SchedulePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.plan.id != widget.plan.id) {
      setting = null;
      hte = null;
      activityType = 'All activities';
      eventStatus = 'All culmination statuses';
    }
    if (widget.openedGroupKeys != null) {
      calendar = false;
      activityType = 'All activities';
      eventStatus = 'All culmination statuses';
      hte = null;
      setting = null;
    }
  }

  void changeMonth(int delta) => setState(() {
    month = DateTime.utc(month.year, month.month + delta);
    selected = month;
  });

  bool matchesEvent(CulminationActivity e) => switch (eventStatus) {
    'Upcoming' => !e.date.isBefore(manilaToday()),
    'Past' => e.date.isBefore(manilaToday()),
    'Confirmed' => e.state == CulminationState.confirmed,
    'Unconfirmed' => e.state == CulminationState.suggested,
    'Cancelled' => e.state == CulminationState.cancelled,
    'Not attending' => e.intent == AttendanceIntent.declined,
    _ => true,
  };

  @override
  Widget build(BuildContext context) {
    bool matchesGroup(DeploymentGroup g) =>
        (hte == null || g.placement.hte == hte) &&
        (setting == null || g.placement.setting == setting);
    final groups = activityType == 'Culminations'
        ? <DeploymentGroup>[]
        : widget.plan.groups
              .where(
                (g) =>
                    matchesGroup(g) &&
                    (widget.openedGroupKeys == null ||
                        widget.openedGroupKeys!.contains(g.key)),
              )
              .toList();
    final events = activityType == 'Deployment starts'
        ? <CulminationActivity>[]
        : culminationActivities(widget.plan, widget.culminationRecords)
              .where(
                (e) =>
                    matchesGroup(e.group) &&
                    matchesEvent(e) &&
                    (widget.openedCulminationKeys == null ||
                        widget.openedCulminationKeys!.contains(e.key)),
              )
              .toList();
    final entries =
        <_ScheduleEntry>[
          for (final g in groups) _ScheduleEntry(g.placement.start, g, null),
          for (final e in events) _ScheduleEntry(e.date, e.group, e),
        ]..sort((a, b) {
          final date = a.date.compareTo(b.date);
          if (date != 0) return date;
          final time = (a.event?.minutes ?? 1440).compareTo(
            b.event?.minutes ?? 1440,
          );
          if (time != 0) return time;
          if ((a.event == null) != (b.event == null)) {
            return a.event == null ? -1 : 1;
          }
          return a.group.key.compareTo(b.group.key);
        });
    final visible = calendar
        ? entries.where((e) => e.date == selected).toList()
        : entries;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        _modeControl(),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final type in [
              'All activities',
              'Deployment starts',
              'Culminations',
            ])
              ChoiceChip(
                label: Text(type),
                selected: activityType == type,
                onSelected: (_) => setState(() => activityType = type),
              ),
          ],
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey(eventStatus),
          initialValue: eventStatus,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Culmination status'),
          items: [
            for (final status in [
              'All culmination statuses',
              'Upcoming',
              'Past',
              'Confirmed',
              'Unconfirmed',
              'Cancelled',
              'Not attending',
            ])
              DropdownMenuItem(value: status, child: Text(status)),
          ],
          onChanged: (value) => setState(() {
            eventStatus = value!;
            if (eventStatus != 'All culmination statuses') {
              activityType = 'Culminations';
            }
          }),
        ),
        const SizedBox(height: 12),
        _institutionFilter(widget.plan.institutions),
        if (widget.openedGroupKeys != null)
          TextButton.icon(
            onPressed: widget.clearNotificationFilter,
            icon: const Icon(Icons.notifications_outlined),
            label: const Text('Showing reminder groups · View all'),
          ),
        if (calendar) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _calendar(groups, events),
            ),
          ),
          const Text(
            'Dots indicate deployment starts; celebration markers indicate culmination dates. Suggested dates are unconfirmed.',
          ),
          const SizedBox(height: 12),
          Text(
            'Activities on ${formatDate(selected)}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ] else ...[
          const SizedBox(height: 12),
          _settingFilters(),
          Text('${entries.length} activities · all dates'),
        ],
        if (visible.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: InfoPanel(
              'No activities for this selection. Change the date or filters.',
            ),
          ),
        for (var i = 0; i < visible.length; i++) ...[
          if (!calendar && (i == 0 || visible[i - 1].date != visible[i].date))
            _dateHeading(visible[i].date),
          if (visible[i].event == null) ...[
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Deployment start',
                style: TextStyle(color: AppColors.muted),
              ),
            ),
            GroupCard(
              visible[i].group,
              confirmations: widget.confirmations,
              readOnly: widget.readOnly,
              onTap: () => widget.onGroup(visible[i].group),
            ),
          ] else
            CulminationCard(
              visible[i].event!,
              readOnly: widget.readOnly,
              onTap: widget.onCulmination == null
                  ? null
                  : () => widget.onCulmination!(visible[i].event!),
            ),
        ],
      ],
    );
  }

  Widget _modeControl() => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: const Color(0xffe5eeff),
      borderRadius: BorderRadius.circular(28),
    ),
    child: Row(
      children: [
        _modeButton(false, 'List', Icons.view_list_outlined),
        const SizedBox(width: 4),
        _modeButton(true, 'Calendar', Icons.calendar_month_outlined),
      ],
    ),
  );

  Widget _modeButton(bool value, String label, IconData icon) => Expanded(
    child: TextButton(
      onPressed: () => setState(() => calendar = value),
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        foregroundColor: calendar == value ? AppColors.teal : AppColors.muted,
        backgroundColor: calendar == value ? Colors.white : null,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _settingFilters() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: ['All settings', 'Clinical', 'Counseling', 'Educational', 'IO']
          .map(
            (s) => Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                showCheckmark: false,
                avatar: s == 'All settings'
                    ? null
                    : Icon(Icons.circle, color: settingColor(s), size: 10),
                label: Text(s),
                selected: (setting ?? 'All settings') == s,
                selectedColor: s == 'All settings'
                    ? AppColors.teal
                    : settingBackground(s),
                labelStyle: TextStyle(
                  color: (setting ?? 'All settings') == s && s == 'All settings'
                      ? Colors.white
                      : AppColors.ink,
                  fontSize: 12,
                  fontWeight: (setting ?? 'All settings') == s
                      ? FontWeight.w600
                      : FontWeight.w400,
                ),
                onSelected: (_) =>
                    setState(() => setting = s == 'All settings' ? null : s),
              ),
            ),
          )
          .toList(),
    ),
  );

  Widget _institutionFilter(List<String> htes) =>
      DropdownButtonFormField<String>(
        key: ValueKey('${widget.plan.id}:$hte'),
        initialValue: hte ?? 'All HTEs',
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'HTE / institution',
          prefixIcon: Icon(Icons.business_outlined, size: 20),
          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
        items: ['All HTEs', ...htes]
            .map(
              (s) => DropdownMenuItem(
                value: s,
                child: Text(
                  s == 'All HTEs' ? 'All institutions' : displayHteName(s),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            )
            .toList(),
        onChanged: (value) =>
            setState(() => hte = value == 'All HTEs' ? null : value),
      );

  Widget _dateHeading(DateTime date) {
    final isToday = date == manilaToday();
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Icon(
              Icons.circle,
              size: 8,
              color: isToday ? AppColors.teal : const Color(0xff788681),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${isToday ? 'Today — ' : ''}${DateFormat('EEEE, MMM d, yyyy').format(date)}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(selected.year, selected.month, selected.day),
      firstDate: DateTime(1900),
      lastDate: DateTime(2173),
    );
    if (picked != null && mounted) {
      setState(() {
        selected = dateOnly(picked);
        month = DateTime.utc(selected.year, selected.month);
      });
    }
  }

  Widget _calendar(
    List<DeploymentGroup> groups,
    List<CulminationActivity> events,
  ) {
    final offset = month.weekday % 7;
    final count = DateTime.utc(month.year, month.month + 1, 0).day;
    final today = manilaToday();
    final starts = <DateTime, Set<String>>{};
    final totals = <DateTime, int>{};
    for (final group in groups) {
      final start = group.placement.start;
      starts.putIfAbsent(start, () => {}).add(group.placement.setting);
      totals.update(start, (count) => count + 1, ifAbsent: () => 1);
    }
    for (final event in events) {
      starts.putIfAbsent(event.date, () => {}).add('culmination');
      totals.update(event.date, (count) => count + 1, ifAbsent: () => 1);
    }
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                DateFormat('MMMM yyyy').format(month),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Previous month',
              onPressed: () => changeMonth(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            IconButton(
              tooltip: 'Next month',
              onPressed: () => changeMonth(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerRight,
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              OutlinedButton.icon(
                onPressed: () => setState(() {
                  selected = manilaToday();
                  month = DateTime.utc(selected.year, selected.month);
                }),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: const StadiumBorder(),
                  side: const BorderSide(color: AppColors.teal),
                ),
                icon: const Icon(Icons.today, size: 16),
                label: const Text('Today', style: TextStyle(fontSize: 12)),
              ),
              TextButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.event_outlined, size: 18),
                label: const Text(
                  'Jump to date',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _settingFilters(),
        const SizedBox(height: 16),
        Row(
          children: ['S', 'M', 'T', 'W', 'T', 'F', 'S']
              .map(
                (label) => Expanded(
                  child: Center(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 4,
            crossAxisSpacing: 2,
            mainAxisExtent: 52,
          ),
          itemCount: ((offset + count + 6) ~/ 7) * 7,
          itemBuilder: (context, index) {
            final number = index - offset + 1;
            final date = DateTime.utc(month.year, month.month, number);
            if (number < 1 || number > count) {
              return Center(
                child: Text(
                  '${date.day}',
                  textScaler: const TextScaler.linear(1),
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xffbdc5c9),
                  ),
                ),
              );
            }
            final settings = starts[date] ?? <String>{};
            final total = totals[date] ?? 0;
            final active = date == selected;
            final isToday = date == today;
            return Semantics(
              label: '${formatDate(date)}, $total deployment groups',
              selected: active,
              button: true,
              excludeSemantics: true,
              child: InkWell(
                onTap: () => setState(() => selected = date),
                borderRadius: BorderRadius.circular(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      constraints: const BoxConstraints(
                        minWidth: 30,
                        minHeight: 30,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: active ? AppColors.teal : null,
                        shape: BoxShape.circle,
                        border: isToday
                            ? Border.all(
                                color: active
                                    ? const Color(0xffa5d0ca)
                                    : AppColors.teal,
                                width: active ? 2 : 1,
                              )
                            : null,
                      ),
                      child: Text(
                        '$number',
                        textScaler: TextScaler.linear(
                          MediaQuery.textScalerOf(
                            context,
                          ).scale(1).clamp(1.0, 1.3),
                        ),
                        style: TextStyle(
                          fontSize: 12,
                          color: active ? Colors.white : AppColors.ink,
                          fontWeight: active || isToday
                              ? FontWeight.w700
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: settings
                          .map(
                            (s) => s == 'culmination'
                                ? const Icon(
                                    Icons.celebration,
                                    size: 10,
                                    color: AppColors.teal,
                                  )
                                : Container(
                                    width: 4,
                                    height: 4,
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: settingColor(s),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        const Text(
          'Dots mark deployment starts; celebration markers show culmination dates. Select a date to review activities.',
          style: TextStyle(fontSize: 11, height: 1.5, color: AppColors.muted),
        ),
      ],
    );
  }
}

class _ScheduleEntry {
  const _ScheduleEntry(this.date, this.group, this.event);
  final DateTime date;
  final DeploymentGroup group;
  final CulminationActivity? event;
}
