import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_controller.dart';
import '../data/plan_store.dart';
import '../domain/models.dart';
import 'design.dart';
import '../domain/culmination.dart';
import 'culmination.dart';
import 'schedule.dart';
import 'backup.dart';

Widget _panel(List<Widget> children, {Color? color}) => Card(
  color: color,
  child: Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  ),
);

Widget _heading(String title, IconData icon, {Widget? trailing}) =>
    LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            trailing != null &&
            (constraints.maxWidth < 330 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.3);
        final heading = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: AppColors.teal),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ),
            if (trailing != null && !stacked) ...[
              const SizedBox(width: 8),
              trailing,
            ],
          ],
        );
        return stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [heading, const SizedBox(height: 8), trailing],
              )
            : heading;
      },
    );

Widget _detail(IconData icon, String text) => Padding(
  padding: const EdgeInsets.only(top: 10),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 18, color: AppColors.muted),
      const SizedBox(width: 9),
      Expanded(
        child: Text(
          text,
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 13,
            height: 1.4,
          ),
        ),
      ),
    ],
  ),
);

String _initials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((s) => s.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  return '${parts.first.characters.first}${parts.length > 1 ? parts.last.characters.first : ''}'
      .toUpperCase();
}

String _recordedAt(String value) {
  final parsed = DateTime.tryParse(value);
  return parsed == null
      ? 'Confirmed reported'
      : 'Confirmed ${DateFormat('MMM d, yyyy · h:mm a').format(parsed.toUtc().add(const Duration(hours: 8)))} PHT';
}

Widget _stats(Plan plan) => Wrap(
  spacing: 8,
  runSpacing: 8,
  children: [
    Pill('${plan.studentCount} students'),
    Pill(
      '${plan.groups.length} groups',
      color: AppColors.ink,
      background: AppColors.pale,
    ),
    Pill(
      '${plan.assignments.length} assignments',
      color: AppColors.muted,
      background: AppColors.pale,
    ),
  ],
);

String? _coverage(Plan plan) {
  final dates = plan.assignments.expand((a) => [a.start, a.end]).toList()
    ..sort();
  return dates.isEmpty
      ? null
      : '${formatDate(dates.first)} – ${formatDate(dates.last)}';
}

class GroupDetails extends StatelessWidget {
  const GroupDetails(this.group, this.controller, {super.key});
  final DeploymentGroup group;
  final AppController controller;

  Future<void> action(
    BuildContext context,
    Iterable<Assignment> assignments,
    bool confirmed,
  ) async {
    try {
      await controller.confirm(assignments, confirmed);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Confirmation could not be saved. Please retry.'),
          ),
        );
      }
    }
  }

  Future<void> clearGroup(BuildContext context) async {
    final clear = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear group confirmations?'),
        content: const Text(
          'This removes the saved reporting confirmations for this group. You can confirm students again individually.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep confirmations'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear confirmations'),
          ),
        ],
      ),
    );
    if (clear == true && context.mounted) {
      await action(context, group.assignments, false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Deployment roster')),
      body: ContentWidth(
        child: _RosterView(
          group: group,
          culmination: CulminationActivity(
            group,
            controller.culminations[group.key],
          ),
          onCulmination: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => CulminationScreen(
                event: CulminationActivity(
                  group,
                  controller.culminations[group.key],
                ),
                controller: controller,
                onRoster: () => Navigator.of(context).pop(),
              ),
            ),
          ),
          confirmations: controller.confirmations,
          busy: controller.busy,
          onChange: (a, value) => action(context, [a], value),
          onRemaining: () => action(
            context,
            group.assignments.where(
              (a) => !controller.confirmations.containsKey(a.id),
            ),
            true,
          ),
          onClear: () => clearGroup(context),
        ),
      ),
    ),
  );
}

class _RosterView extends StatelessWidget {
  const _RosterView({
    required this.group,
    required this.confirmations,
    this.busy = false,
    this.readOnly = false,
    this.onChange,
    this.onRemaining,
    this.onClear,
    this.culmination,
    this.onCulmination,
  });
  final DeploymentGroup group;
  final Map<String, String> confirmations;
  final bool busy, readOnly;
  final void Function(Assignment, bool)? onChange;
  final VoidCallback? onRemaining, onClear;
  final CulminationActivity? culmination;
  final VoidCallback? onCulmination;

  @override
  Widget build(BuildContext context) {
    final a = group.placement;
    final count = group.confirmedCount(confirmations),
        total = group.assignments.length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        if (readOnly) ...[
          const InfoPanel(
            'Saved plan · Read only. Reporting records are shown as saved with this plan.',
          ),
          const SizedBox(height: 12),
        ],
        _panel([
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SettingPill(a.setting),
              Pill(
                group.status(confirmations, manilaToday()),
                color: count == total ? AppColors.teal : AppColors.muted,
                background: count == total
                    ? const Color(0xffe6f4f2)
                    : AppColors.pale,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            displayHteName(a.hte),
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              height: 1.25,
            ),
          ),
          _detail(
            Icons.calendar_today_outlined,
            '${formatDate(a.start)} – ${formatDate(a.end)}',
          ),
          _detail(
            Icons.people_outline,
            '$total ${total == 1 ? 'student' : 'students'} assigned',
          ),
        ]),
        _panel([
          _heading('Reporting confirmation', Icons.fact_check_outlined),
          const SizedBox(height: 14),
          Text(
            '$count of $total confirmed reported',
            style: const TextStyle(
              fontSize: 21,
              color: AppColors.teal,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: total == 0 ? 0 : count / total,
            minHeight: 7,
            borderRadius: BorderRadius.circular(8),
            backgroundColor: AppColors.pale,
          ),
          if (!readOnly) ...[
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: busy || count == total ? null : onRemaining,
              icon: Icon(
                count == total
                    ? Icons.check_circle_outline
                    : Icons.person_add_alt_1_outlined,
              ),
              label: Text(
                count == total
                    ? 'All students confirmed'
                    : 'Confirm remaining (${total - count})',
              ),
            ),
            if (count > 0)
              TextButton.icon(
                onPressed: busy ? null : onClear,
                icon: const Icon(Icons.restart_alt, size: 18),
                label: const Text('Clear group confirmations'),
              ),
          ],
        ]),
        const SizedBox(height: 18),
        _heading(
          'Student roster',
          Icons.people_outline,
          trailing: Text(
            '$total students',
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ),
        const SizedBox(height: 8),
        ...group.assignments.map((student) {
          final record = confirmations[student.id];
          return Card(
            child: CheckboxListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 10,
              ),
              secondary: CircleAvatar(
                radius: 20,
                backgroundColor: record != null
                    ? AppColors.mint
                    : AppColors.pale,
                foregroundColor: AppColors.teal,
                child: Text(
                  _initials(student.student),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              title: Text(
                student.student,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(
                  record == null
                      ? (a.start.isAfter(manilaToday())
                            ? 'Scheduled · Not yet confirmed'
                            : 'Awaiting confirmation')
                      : _recordedAt(record),
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: record == null ? AppColors.muted : AppColors.teal,
                  ),
                ),
              ),
              value: record != null,
              onChanged: readOnly || busy
                  ? null
                  : (value) => onChange?.call(student, value!),
            ),
          );
        }),
        if (culmination != null)
          CulminationCard(
            culmination!,
            onTap: onCulmination,
            readOnly: readOnly,
          ),
        const SizedBox(height: 16),
        const InfoPanel(
          'Confirmation records reporting to a placement, not completed hours or attendance throughout. The timestamp is when confirmation was saved, not a measured arrival time.',
        ),
      ],
    );
  }
}

class ImportReview extends StatefulWidget {
  const ImportReview(this.preview, this.controller, {super.key});
  final ImportPreview preview;
  final AppController controller;
  @override
  State<ImportReview> createState() => _ImportReviewState();
}

class _ImportReviewState extends State<ImportReview> {
  bool reviewed = false, saving = false;
  late final label = TextEditingController(text: widget.preview.plan.label);
  @override
  void dispose() {
    label.dispose();
    super.dispose();
  }

  Future<void> _activatePlan(PlanDiff diff) async {
    setState(() => saving = true);
    final plan = widget.preview.plan;
    try {
      await widget.controller.activate(
        Plan(
          id: plan.id,
          label: label.text.trim(),
          filename: plan.filename,
          importedAt: plan.importedAt,
          assignments: plan.assignments,
          rules: plan.rules,
        ),
        carry: diff.carried,
      );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save this plan. Please retry.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview, plan = preview.plan;
    final current = widget.controller.active;
    final diff = PlanDiff(current, plan, widget.controller.confirmations);
    final eventDiff = CulminationDiff(
      current,
      plan,
      widget.controller.culminations,
    );
    final coverage = _coverage(plan);
    final blocking = preview.findings.where((f) => f.blocking).length;
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Review deployment plan')),
        body: ContentWidth(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              _panel([
                _heading(
                  'Workbook review',
                  Icons.description_outlined,
                  trailing: Icon(
                    preview.canActivate
                        ? Icons.check_circle_outline
                        : Icons.error_outline,
                    color: preview.canActivate
                        ? AppColors.teal
                        : AppColors.amber,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  preview.canActivate
                      ? 'Ready for your review'
                      : 'Resolve workbook issues first',
                  style: const TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  plan.filename,
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: label,
                  enabled: !saving,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Plan / semester label',
                  ),
                ),
                const SizedBox(height: 16),
                _stats(plan),
                if (coverage != null)
                  _detail(Icons.date_range_outlined, coverage),
              ]),
              const SizedBox(height: 12),
              ExpansionTile(
                title: const Text('Culmination review'),
                subtitle: Text(
                  '${eventDiff.carried.length} saved activities carry forward · ${eventDiff.needsReview.length} previous activities need review',
                ),
                children: [
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'Only groups with identical HTE, setting, dates and student roster retain saved culmination details. Other groups begin with an unconfirmed end-date suggestion; previous records stay in plan history.',
                    ),
                  ),
                  for (final key in eventDiff.carried.keys)
                    ListTile(
                      title: Text(
                        displayHteName(plan.groupsByKey[key]!.placement.hte),
                      ),
                      subtitle: Text(
                        'Carry forward · ${formatDate(CulminationActivity(plan.groupsByKey[key]!, eventDiff.carried[key]).date)}',
                      ),
                    ),
                  for (final key in eventDiff.needsReview)
                    ListTile(
                      title: Text(
                        displayHteName(
                          current!.groupsByKey[key]!.placement.hte,
                        ),
                      ),
                      subtitle: const Text(
                        'Needs review · previous details remain in archived plan',
                      ),
                    ),
                ],
              ),
              _heading(
                'Validation findings',
                Icons.fact_check_outlined,
                trailing: Pill(
                  blocking == 0 ? 'No blocking findings' : '$blocking blocking',
                  color: blocking == 0 ? AppColors.teal : AppColors.amber,
                  background: blocking == 0
                      ? const Color(0xffe6f4f2)
                      : const Color(0xfffef3c7),
                ),
              ),
              const SizedBox(height: 8),
              if (preview.findings.isEmpty)
                _panel([
                  _detail(
                    Icons.check_circle_outline,
                    'Workbook checks passed. Review the plan details and source rules before activating.',
                  ),
                ]),
              ...preview.findings.map(
                (f) => _panel([
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        f.blocking ? Icons.error_outline : Icons.info_outline,
                        color: f.blocking ? AppColors.amber : AppColors.teal,
                        size: 21,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              f.blocking
                                  ? 'Needs correction'
                                  : 'For your review',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: f.blocking
                                    ? AppColors.amber
                                    : AppColors.teal,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              f.message,
                              style: const TextStyle(fontSize: 13, height: 1.5),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ]),
              ),
              if (!preview.canActivate) ...[
                const SizedBox(height: 8),
                const InfoPanel(
                  'Correct the workbook and choose it again. This import cannot be activated; your current plan and confirmations remain intact.',
                  warning: true,
                ),
                TextButton.icon(
                  onPressed: saving ? null : () => Navigator.pop(context),
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Back to choose a corrected workbook'),
                ),
              ],
              Card(
                child: ExpansionTile(
                  leading: const Icon(
                    Icons.rule_outlined,
                    color: AppColors.teal,
                  ),
                  title: const Text(
                    'Source rules',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Review before activating',
                    style: TextStyle(fontSize: 12),
                  ),
                  children: plan.rules.isEmpty
                      ? [
                          const ListTile(
                            title: Text('No source rules available.'),
                          ),
                        ]
                      : plan.rules
                            .map(
                              (rule) => ListTile(
                                title: Text(
                                  rule,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.5,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                ),
              ),
              if (current != null) ...[
                const SizedBox(height: 16),
                _panel([
                  _heading(
                    'Replacement comparison',
                    Icons.compare_arrows_outlined,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Replacing ${current.label}',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Pill('${diff.added.length} added / updated'),
                      Pill(
                        '${diff.removed.length} removed / previous',
                        color: AppColors.muted,
                        background: AppColors.pale,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${diff.carried.length} unchanged reporting confirmations can carry forward.',
                    style: const TextStyle(fontSize: 13, height: 1.5),
                  ),
                  if (diff.changedConfirmed.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    InfoPanel(
                      '${diff.changedConfirmed.length} changed or removed confirmed assignments need review. Their original confirmations stay with the previous plan.',
                      warning: true,
                    ),
                  ],
                  const Divider(height: 28),
                  const Text(
                    'The previous plan and its confirmations remain in saved-plan history.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                      height: 1.5,
                    ),
                  ),
                ]),
                _assignmentChanges('Added / changed assignments', diff.added),
                _assignmentChanges(
                  'Removed / previous assignments',
                  diff.removed,
                ),
              ],
              const SizedBox(height: 16),
              const InfoPanel(
                'Activation turns on deployment reminders using your saved timings. Android notification permission is required. You can turn reminders off in Settings.',
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 0,
                  vertical: 8,
                ),
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'I reviewed the findings, student matching, and source rules.',
                  style: TextStyle(fontSize: 13, height: 1.5),
                ),
                value: reviewed,
                onChanged: preview.canActivate && !saving
                    ? (value) => setState(() => reviewed = value!)
                    : null,
              ),
              FilledButton.icon(
                onPressed:
                    preview.canActivate &&
                        reviewed &&
                        !saving &&
                        label.text.trim().isNotEmpty
                    ? () => _activatePlan(diff)
                    : null,
                icon: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_circle_outline),
                label: Text(saving ? 'Saving…' : 'Activate reviewed plan'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _assignmentChanges(String title, List<Assignment> assignments) => Card(
    child: ExpansionTile(
      title: Text(
        title,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        '${assignments.length} assignments',
        style: const TextStyle(fontSize: 12),
      ),
      children: assignments
          .map(
            (a) => ListTile(
              title: Text(a.student),
              subtitle: Text(
                '${a.setting} · ${displayHteName(a.hte)}\n${formatDate(a.start)} – ${formatDate(a.end)}',
              ),
            ),
          )
          .toList(),
    ),
  );
}

class SettingsPanel extends StatefulWidget {
  const SettingsPanel(this.controller, {required this.onImport, super.key});
  final AppController controller;
  final VoidCallback onImport;
  @override
  State<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<SettingsPanel> {
  bool saving = false;
  AppController get c => widget.controller;

  Future<void> _run(Future<void> Function() operation, String failure) async {
    if (saving || c.busy) return;
    setState(() => saving = true);
    try {
      await operation();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure)));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _save({
    bool? enabled,
    TimeOfDay? morning,
    bool? followUp,
    TimeOfDay? afternoon,
    int? snooze,
  }) async {
    final p = c.preferences;
    await _run(
      () => c.savePreferences(
        p.copyWith(
          enabled: enabled,
          hour: morning?.hour,
          minute: morning?.minute,
          followUpEnabled: followUp,
          followUpHour: afternoon?.hour,
          followUpMinute: afternoon?.minute,
          snoozeMinutes: snooze,
        ),
      ),
      'Reminder preferences could not be saved. Please retry.',
    );
  }

  Future<void> _pickTime(bool followUp) async {
    final p = c.preferences;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: followUp ? p.followUpHour : p.hour,
        minute: followUp ? p.followUpMinute : p.minute,
      ),
    );
    if (picked != null && mounted) {
      await _save(
        morning: followUp ? null : picked,
        afternoon: followUp ? picked : null,
      );
    }
  }

  Future<void> _customSnooze() async {
    final input = TextEditingController(text: '${c.preferences.snoozeMinutes}');
    String? error;
    final value = await showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Remind-later delay'),
          content: TextField(
            controller: input,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Minutes',
              helperText: 'Between 5 and 1440 minutes',
              errorText: error,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final minutes = int.tryParse(input.text);
                if (minutes == null || minutes < 5 || minutes > 1440) {
                  update(() => error = 'Enter 5–1440 minutes.');
                } else {
                  Navigator.pop(context, minutes);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    // Keep the controller alive through the dialog's closing animation.
    if (value != null && mounted) await _save(snooze: value);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    input.dispose();
  }

  String _time(int hour, int minute) =>
      DateFormat('hh:mm a').format(DateTime(2000, 1, 1, hour, minute));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final p = c.preferences, plan = c.active;
      final disabled = saving || c.busy;
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          _panel([
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Pill(
                      plan == null ? 'No active plan' : 'Active plan',
                    ),
                  ),
                ),
                const Icon(
                  Icons.inventory_2_outlined,
                  color: AppColors.teal,
                  size: 22,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              plan?.label ?? 'Import your deployment plan',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              plan == null
                  ? 'Your schedule appears after a reviewed workbook is activated.'
                  : '${plan.filename} · Imported ${DateFormat('MMM d, yyyy').format(plan.importedAt.toUtc().add(const Duration(hours: 8)))}',
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 12,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            _adaptiveActions(context, [
              OutlinedButton.icon(
                onPressed: disabled ? null : widget.onImport,
                icon: const Icon(Icons.file_upload_outlined, size: 18),
                label: const Text('Import / replace'),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => SavedPlansScreen(c))),
                icon: const Icon(Icons.history, size: 18),
                label: Text('Plan history (${c.plans.length})'),
              ),
            ]),
            const Divider(height: 26),
            const Text(
              'Reminders turn on automatically when a reviewed imported plan is activated, subject to Android notification permission.',
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: AppColors.muted,
              ),
            ),
          ]),
          _panel([
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Pill(
                  c.notificationsAllowed
                      ? 'Notifications allowed'
                      : 'Notifications not allowed',
                  color: c.notificationsAllowed
                      ? AppColors.teal
                      : AppColors.amber,
                  background: c.notificationsAllowed
                      ? AppColors.mint
                      : const Color(0xfffef3c7),
                ),
                Icon(
                  c.notificationsAllowed
                      ? Icons.notifications_active_outlined
                      : Icons.notifications_off_outlined,
                  color: AppColors.teal,
                  size: 22,
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Android notifications',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 5),
            Text(
              c.notificationsAllowed
                  ? 'Local alerts can appear while the app is closed.'
                  : 'Allow notifications to receive deployment reminders. Your plan remains saved.',
              style: const TextStyle(
                fontSize: 12,
                height: 1.5,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 12),
            _adaptiveActions(context, [
              TextButton.icon(
                onPressed: disabled
                    ? null
                    : () => _run(
                        c.reconcile,
                        'Notification status could not be refreshed.',
                      ),
                icon: const Icon(Icons.sync, size: 17),
                label: const Text('Refresh status'),
              ),
              FilledButton.tonalIcon(
                onPressed: disabled
                    ? null
                    : () => _run(
                        () async {
                          await c.reminders.test();
                          c.notificationsAllowed = await c.reminders
                              .permission();
                        },
                        'Test alert could not be shown. Check notification permissions in Android Settings.',
                      ),
                icon: const Icon(Icons.send_outlined, size: 17),
                label: const Text('Send test notification'),
              ),
            ]),
          ]),
          _panel([
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Activity reminders',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 5),
                      Text(
                        'Deployments, culminations and reporting follow-ups',
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Switch(
                  value: p.enabled,
                  onChanged: disabled ? null : (value) => _save(enabled: value),
                ),
              ],
            ),
            const Divider(height: 28),
            _heading('Morning activity summary', Icons.wb_sunny_outlined),
            const SizedBox(height: 6),
            const Text(
              'Covers deployment starts, confirmed culminations and unconfirmed culmination prompts for today and tomorrow. Empty days are skipped.',
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Culmination reminders'),
              subtitle: const Text(
                'In the morning summary one day before and on the date. Unconfirmed dates prompt you to confirm the schedule. No separate timed alert.',
              ),
              value: p.culminationEnabled,
              onChanged: disabled || !p.enabled
                  ? null
                  : (value) => _run(
                      () => c.savePreferences(
                        p.copyWith(culminationEnabled: value),
                      ),
                      'Could not save culmination reminder settings.',
                    ),
            ),
            _timeTile(
              _time(p.hour, p.minute),
              'Philippine Standard Time (Asia/Manila)',
              disabled || !p.enabled ? null : () => _pickTime(false),
            ),
            const Divider(height: 30),
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.fact_check_outlined,
                            size: 19,
                            color: AppColors.teal,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Reporting confirmation follow-up',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Covers groups that have started but still have unconfirmed reporting.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Switch(
                  value: p.followUpEnabled,
                  onChanged: disabled || !p.enabled
                      ? null
                      : (value) => _save(followUp: value),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _timeTile(
              _time(p.followUpHour, p.followUpMinute),
              p.followUpEnabled && p.enabled
                  ? 'Asia/Manila · Follow-up enabled'
                  : 'Asia/Manila · Follow-up inactive',
              disabled || !p.enabled || !p.followUpEnabled
                  ? null
                  : () => _pickTime(true),
              inactive: !p.enabled || !p.followUpEnabled,
            ),
            const Divider(height: 30),
            _heading(
              'Remind-later delay',
              Icons.snooze_outlined,
              trailing: Pill('${p.snoozeMinutes} min'),
            ),
            const SizedBox(height: 6),
            const Text(
              'Standard snooze duration for notification alerts.',
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 12),
            _options(
              context,
              values: const [30, 60, 120],
              selected: p.snoozeMinutes,
              label: (value) => '$value mins',
              onSelected: disabled ? null : (value) => _save(snooze: value),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: disabled ? null : _customSnooze,
                child: Text(
                  [30, 60, 120].contains(p.snoozeMinutes)
                      ? 'Custom duration'
                      : 'Custom: ${p.snoozeMinutes} minutes',
                ),
              ),
            ),
            if (saving) const LinearProgressIndicator(minHeight: 2),
          ]),
          _panel([
            _heading('Long-gap threshold', Icons.calendar_today_outlined),
            const SizedBox(height: 6),
            const Text(
              'Calendar interval threshold for reviewing long waiting periods between rotations.',
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 14),
            _options(
              context,
              values: ({7, 14, 21, 28, c.longGapDays}.toList()..sort()),
              selected: c.longGapDays,
              label: (value) =>
                  value == 14 ? '14 days (default)' : '$value days',
              twoColumns: true,
              onSelected: disabled
                  ? null
                  : (value) => _run(
                      () => c.saveGapThreshold(value),
                      'Gap threshold could not be saved. Please retry.',
                    ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Monitoring only · Does not send extra reminders or indicate academic delay.',
              style: TextStyle(
                fontSize: 11,
                height: 1.5,
                color: AppColors.muted,
                fontStyle: FontStyle.italic,
              ),
            ),
          ]),
          const SizedBox(height: 14),
          const Text(
            'ANDROID NOTIFICATION PREVIEW',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: .7,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 8),
          _notificationPreview(p),
          const SizedBox(height: 12),
          _panel([
            _heading(
              'Local storage & data integrity',
              Icons.verified_user_outlined,
            ),
            const SizedBox(height: 10),
            const Text(
              'Your records stay on this device unless you export a password-protected backup. No external accounts or automatic cloud sync are used. Save a backup before uninstalling or clearing app storage, and keep the original workbook separately.',
              style: TextStyle(
                fontSize: 12,
                height: 1.6,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: disabled
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => BackupScreen(c)),
                    ),
              icon: const Icon(Icons.save_alt_outlined),
              label: const Text('Backup & restore'),
            ),
            const SizedBox(height: 12),
            const Text(
              'Android may delay alerts because of battery restrictions, shutdown, or force-stop.',
              style: TextStyle(
                fontSize: 11,
                height: 1.5,
                color: AppColors.muted,
              ),
            ),
          ], color: AppColors.pale),
        ],
      );
    },
  );

  Widget _timeTile(
    String value,
    String subtitle,
    VoidCallback? onTap, {
    bool inactive = false,
  }) => Material(
    color: inactive ? const Color(0xfff7f9fc) : AppColors.pale,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: const BorderSide(color: AppColors.line),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(
              Icons.schedule,
              color: inactive ? AppColors.muted : AppColors.teal,
              size: 21,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: inactive ? AppColors.muted : AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11,
                      height: 1.4,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              inactive ? Icons.pause_circle_outline : Icons.edit_outlined,
              size: 19,
              color: inactive ? AppColors.muted : AppColors.teal,
            ),
          ],
        ),
      ),
    ),
  );

  Widget _notificationPreview(ReminderPreferences p) {
    final today = manilaToday();
    final groups = c.active == null
        ? <DeploymentGroup>[]
        : morningSummaryGroups(c.active!, today);
    final now = groups.where((g) => g.placement.start == today).length;
    final next = groups.length - now;
    return Semantics(
      label: 'Notification preview. No student names are shown.',
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xff213145),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.calendar_month,
                  size: 16,
                  color: AppColors.mint,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Internship Deployment Reminder · ${_time(p.hour, p.minute)}',
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xffdce9ff),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Deployment summary',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              groups.isEmpty
                  ? 'No groups start today or tomorrow. No morning alert is needed.'
                  : '$now ${now == 1 ? 'group starts' : 'groups start'} today · $next ${next == 1 ? 'group starts' : 'groups start'} tomorrow.',
              style: const TextStyle(
                fontSize: 12,
                height: 1.5,
                color: Color(0xffdce9ff),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Group counts only. Student names stay private.',
              style: TextStyle(fontSize: 11, color: Color(0xffdce9ff)),
            ),
            const Divider(height: 24, color: Color(0xff3a4b5c)),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _previewAction(Icons.calendar_month_outlined, 'View schedule'),
                _previewAction(
                  Icons.snooze_outlined,
                  'Remind later (${p.snoozeMinutes}m)',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _previewAction(IconData icon, String title) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
    decoration: BoxDecoration(
      color: const Color(0xff35495c),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: AppColors.mint),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            title,
            style: const TextStyle(fontSize: 11, color: AppColors.mint),
          ),
        ),
      ],
    ),
  );

  Widget _adaptiveActions(BuildContext context, List<Widget> actions) =>
      LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 290 ||
              MediaQuery.textScalerOf(context).scale(1) > 1.3) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: actions
                  .map(
                    (action) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: action,
                    ),
                  )
                  .toList(),
            );
          }
          return Row(
            children: [
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: actions[i]),
              ],
            ],
          );
        },
      );

  Widget _options(
    BuildContext context, {
    required List<int> values,
    required int selected,
    required String Function(int) label,
    required ValueChanged<int>? onSelected,
    bool twoColumns = false,
  }) => LayoutBuilder(
    builder: (context, constraints) {
      final columns =
          MediaQuery.textScalerOf(context).scale(1) > 1.4 ||
              constraints.maxWidth < 250
          ? 1
          : twoColumns
          ? 2
          : 3;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: values
            .map(
              (value) => SizedBox(
                width: (constraints.maxWidth - (columns - 1) * 8) / columns,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: selected == value
                        ? AppColors.teal
                        : Colors.white,
                    foregroundColor: selected == value
                        ? Colors.white
                        : AppColors.muted,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                    side: BorderSide(
                      color: selected == value
                          ? AppColors.teal
                          : AppColors.line,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: onSelected == null
                      ? null
                      : () => onSelected(value),
                  child: Text(
                    label(value),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
            )
            .toList(),
      );
    },
  );
}

class SavedPlansScreen extends StatelessWidget {
  const SavedPlansScreen(this.controller, {super.key});
  final AppController controller;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final plans = List<Plan>.of(controller.plans)
        ..sort((a, b) {
          if (a.id == controller.active?.id) return -1;
          if (b.id == controller.active?.id) return 1;
          return b.importedAt.compareTo(a.importedAt);
        });
      final archived = plans
          .where((p) => p.id != controller.active?.id)
          .toList();
      return Scaffold(
        appBar: AppBar(title: const Text('Saved plans')),
        body: ContentWidth(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              const InfoPanel(
                'Previous plans keep their original reporting confirmations. Saved plans open for read-only viewing.',
              ),
              const SizedBox(height: 20),
              if (plans.isEmpty)
                _panel([
                  const Icon(
                    Icons.inventory_2_outlined,
                    size: 42,
                    color: AppColors.teal,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'No saved plans yet',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Import and activate a reviewed workbook to save your first deployment plan.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, height: 1.5),
                  ),
                ]),
              ...plans.map(
                (plan) =>
                    _planCard(context, plan, plan.id == controller.active?.id),
              ),
              if (plans.isNotEmpty && archived.isEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'No earlier plans yet. When you activate a replacement, the previous plan will appear here.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.muted,
                    height: 1.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );

  Widget _planCard(BuildContext context, Plan plan, bool active) {
    final coverage = _coverage(plan);
    return _panel([
      Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Pill(
                active ? 'Active plan' : 'Archived',
                color: active ? AppColors.teal : AppColors.muted,
                background: active ? const Color(0xffe6f4f2) : AppColors.pale,
              ),
            ),
          ),
          Icon(
            active ? Icons.description_outlined : Icons.inventory_2_outlined,
            color: AppColors.teal,
          ),
        ],
      ),
      const SizedBox(height: 12),
      Text(
        plan.label,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      ),
      _detail(Icons.description_outlined, plan.filename),
      _detail(
        Icons.history,
        'Imported ${DateFormat('MMM d, yyyy · h:mm a').format(plan.importedAt.toUtc().add(const Duration(hours: 8)))} PHT',
      ),
      if (coverage != null) _detail(Icons.date_range_outlined, coverage),
      const SizedBox(height: 14),
      _stats(plan),
      const Divider(height: 26),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) =>
                  HistoryScreen(plan, controller.store, active: active),
            ),
          ),
          icon: const Icon(Icons.arrow_forward, size: 18),
          iconAlignment: IconAlignment.end,
          label: const Text('View schedule'),
        ),
      ),
    ]);
  }
}

class HistoryScreen extends StatelessWidget {
  const HistoryScreen(this.plan, this.store, {this.active = false, super.key});
  final Plan plan;
  final PlanStore store;
  final bool active;
  void openRoster(
    BuildContext context,
    DeploymentGroup group,
    Map<String, String> confirmations,
    Map<String, CulminationRecord> records,
  ) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Saved deployment roster')),
        body: ContentWidth(
          child: _RosterView(
            group: group,
            confirmations: confirmations,
            culmination: CulminationActivity(group, records[group.key]),
            readOnly: true,
          ),
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(plan.label)),
    body: ContentWidth(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: InfoPanel(
              '${active ? 'Active' : 'Archived'} plan · Read only. Reporting confirmations are shown as saved with this plan.',
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Object>>(
              future: Future.wait<Object>([
                store.confirmations(plan.id),
                store.culminations(plan.id),
              ]),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text('Could not load saved confirmations.'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                return SchedulePanel(
                  plan: plan,
                  readOnly: true,
                  confirmations: snapshot.data![0] as Map<String, String>,
                  culminationRecords:
                      snapshot.data![1] as Map<String, CulminationRecord>,
                  onCulmination: (event) => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => CulminationScreen(
                        event: event,
                        readOnly: true,
                        onRoster: () => openRoster(
                          context,
                          event.group,
                          snapshot.data![0] as Map<String, String>,
                          snapshot.data![1] as Map<String, CulminationRecord>,
                        ),
                      ),
                    ),
                  ),
                  onGroup: (group) => openRoster(
                    context,
                    group,
                    snapshot.data![0] as Map<String, String>,
                    snapshot.data![1] as Map<String, CulminationRecord>,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
