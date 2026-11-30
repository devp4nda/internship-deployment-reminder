import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../app_controller.dart';
import '../domain/culmination.dart';
import '../domain/models.dart';
import 'design.dart';

String culminationDate(DateTime date) => DateFormat('MMM d, yyyy').format(date);
String culminationTime(int? minutes) => minutes == null
    ? 'Time not specified'
    : '${DateFormat('h:mm a').format(DateTime(2000, 1, 1, minutes ~/ 60, minutes % 60))} PHT';

class CulminationCard extends StatelessWidget {
  const CulminationCard(
    this.event, {
    this.onTap,
    this.readOnly = false,
    super.key,
  });
  final CulminationActivity event;
  final VoidCallback? onTap;
  final bool readOnly;
  @override
  Widget build(BuildContext context) => Card(
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                const Icon(
                  Icons.celebration_outlined,
                  color: AppColors.teal,
                  size: 20,
                ),
                const Text(
                  'Culmination activity',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                SettingPill(event.group.placement.setting),
                Pill(event.state.label),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              displayHteName(event.group.placement.hte),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              '${culminationDate(event.date)} · ${culminationTime(event.minutes)}',
            ),
            if (event.state == CulminationState.suggested)
              const Text(
                'Suggested from deployment end date — confirm schedule.',
                style: TextStyle(color: AppColors.amber),
              ),
            Text('Attendance intention: ${event.intent.label}'),
            Text('Actual attendance: ${event.outcome.label}'),
            if (event.intent == AttendanceIntent.declined)
              const Text('Reminders muted for this activity.'),
            if (readOnly) const Text('Saved plan · Read only'),
            if (onTap != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  readOnly
                      ? 'View culmination details →'
                      : event.state == CulminationState.suggested
                      ? 'Confirm culmination schedule →'
                      : 'View / manage culmination →',
                  style: const TextStyle(color: AppColors.teal),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class CulminationScreen extends StatefulWidget {
  const CulminationScreen({
    required this.event,
    this.controller,
    this.onRoster,
    this.readOnly = false,
    super.key,
  });
  final CulminationActivity event;
  final AppController? controller;
  final VoidCallback? onRoster;
  final bool readOnly;
  @override
  State<CulminationScreen> createState() => _CulminationScreenState();
}

class _CulminationScreenState extends State<CulminationScreen> {
  late CulminationActivity original;
  late CulminationState state;
  late DateTime date;
  int? minutes;
  late AttendanceIntent intent;
  late AttendanceOutcome outcome;
  bool acknowledge = false, saving = false;
  bool get readOnly => widget.readOnly || widget.controller == null;
  @override
  void initState() {
    super.initState();
    original = widget.event;
    reset();
  }

  void reset() {
    state = original.state;
    date = original.date;
    minutes = original.minutes;
    intent = original.intent;
    outcome = original.outcome;
    acknowledge = false;
  }

  bool get scheduleChanged =>
      state != original.state ||
      (state != CulminationState.suggested &&
          (date != original.date || minutes != original.minutes));
  bool get needsReset =>
      original.outcome != AttendanceOutcome.unknown && scheduleChanged;

  Future<void> save() async {
    setState(() => saving = true);
    try {
      final record = original.revise(
        state: state,
        date: state == CulminationState.suggested ? null : date,
        minutes: minutes,
        intent: intent,
        outcome: outcome,
        resetAttendance: needsReset && acknowledge,
      );
      await widget.controller!.saveCulmination(
        record,
        resetAttendance: needsReset && acknowledge,
      );
      if (!mounted) return;
      setState(() {
        original = CulminationActivity(original.group, record);
        reset();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Culmination details saved.')),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is FormatException
                  ? error.message.toString()
                  : error is StateError
                  ? error.message.toString()
                  : 'Could not save this activity. Your deployment records are unchanged. Please retry.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canRecord =
        state == CulminationState.confirmed && !date.isAfter(manilaToday());
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Culmination activity')),
        body: ContentWidth(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              CulminationCard(original, readOnly: readOnly),
              Text(
                'Deployment: ${culminationDate(original.group.placement.start)} – ${culminationDate(original.group.placement.end)}',
              ),
              Text(
                '${original.group.assignments.length} students · ${original.group.placement.setting}',
              ),
              if (widget.onRoster != null)
                TextButton.icon(
                  onPressed: saving ? null : widget.onRoster,
                  icon: const Icon(Icons.groups_outlined),
                  label: const Text('Open deployment roster'),
                ),
              const InfoPanel(
                'Culmination scheduling and coordinator attendance do not change student reporting, deployment dates, or completed internship hours.',
              ),
              if (!readOnly) ...[
                const SizedBox(height: 16),
                DropdownButtonFormField<CulminationState>(
                  key: ValueKey('state:${state.name}'),
                  initialValue: state,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Schedule status',
                  ),
                  items: [
                    for (final s in CulminationState.values)
                      DropdownMenuItem(value: s, child: Text(s.label)),
                  ],
                  onChanged: saving
                      ? null
                      : (s) => setState(() {
                          state = s!;
                          if (state == CulminationState.suggested) {
                            date = original.group.placement.end;
                            minutes = null;
                          }
                          acknowledge = false;
                        }),
                ),
                const SizedBox(height: 12),
                if (state == CulminationState.suggested)
                  OutlinedButton.icon(
                    onPressed: saving
                        ? null
                        : () => setState(
                            () => state = CulminationState.confirmed,
                          ),
                    icon: const Icon(Icons.event_available_outlined),
                    label: const Text('Confirm suggested date'),
                  ),
                OutlinedButton.icon(
                  onPressed: saving || state == CulminationState.cancelled
                      ? null
                      : () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: date,
                            firstDate: DateTime(1),
                            lastDate: DateTime(9999, 12, 31),
                          );
                          if (picked != null && mounted) {
                            setState(() {
                              date = dateOnly(picked);
                              state = CulminationState.confirmed;
                              acknowledge = false;
                            });
                          }
                        },
                  icon: const Icon(Icons.event_outlined),
                  label: Text('Event date: ${culminationDate(date)}'),
                ),
                if (state == CulminationState.suggested)
                  const Text(
                    'This is an unconfirmed suggestion, not a scheduled event.',
                  ),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: saving || state != CulminationState.confirmed
                          ? null
                          : () async {
                              final picked = await showTimePicker(
                                context: context,
                                initialTime: TimeOfDay(
                                  hour: (minutes ?? 540) ~/ 60,
                                  minute: (minutes ?? 540) % 60,
                                ),
                              );
                              if (picked != null && mounted) {
                                setState(() {
                                  minutes = picked.hour * 60 + picked.minute;
                                  acknowledge = false;
                                });
                              }
                            },
                      icon: const Icon(Icons.schedule),
                      label: Text(culminationTime(minutes)),
                    ),
                    if (minutes != null)
                      TextButton(
                        onPressed: saving
                            ? null
                            : () => setState(() {
                                minutes = null;
                                acknowledge = false;
                              }),
                        child: const Text('Clear time'),
                      ),
                  ],
                ),
                const Text(
                  'Philippine Standard Time. Morning summaries only; no separate alert at the entered time.',
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<AttendanceIntent>(
                  key: ValueKey('intent:${intent.name}'),
                  initialValue: intent,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Your attendance intention',
                  ),
                  items: [
                    for (final i in AttendanceIntent.values)
                      DropdownMenuItem(value: i, child: Text(i.label)),
                  ],
                  onChanged: saving ? null : (i) => setState(() => intent = i!),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<AttendanceOutcome>(
                  key: ValueKey('outcome:${outcome.name}'),
                  initialValue: outcome,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Your actual attendance',
                  ),
                  items: [
                    for (final o in AttendanceOutcome.values)
                      DropdownMenuItem(value: o, child: Text(o.label)),
                  ],
                  onChanged: saving || !canRecord || needsReset
                      ? null
                      : (o) => setState(() => outcome = o!),
                ),
                if (!canRecord)
                  const Text(
                    'Record actual attendance on the confirmed event date or afterward. It is never filled in automatically.',
                  ),
                if (needsReset)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: acknowledge,
                    onChanged: saving
                        ? null
                        : (v) => setState(() => acknowledge = v ?? false),
                    title: const Text(
                      'I acknowledge that changing this schedule clears the recorded attendance outcome.',
                    ),
                  ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: saving || (needsReset && !acknowledge)
                      ? null
                      : save,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(saving ? 'Saving…' : 'Save culmination details'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
