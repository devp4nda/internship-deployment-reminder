import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_controller.dart';
import '../domain/app_backup.dart';
import '../services/backup_files.dart';
import 'design.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen(this.controller, {this.files, super.key});
  final AppController controller;
  final BackupFiles? files;
  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  late final files = widget.files ?? BackupFiles();
  AppBackup? preview;
  bool working = false, replaceAccepted = false;
  String? error, status;

  Future<void> _run(Future<void> Function() action) async {
    if (working || widget.controller.busy) return;
    setState(() {
      working = true;
      error = null;
      status = null;
    });
    try {
      await action();
    } on FormatException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'The operation could not be completed. Please retry.',
        );
      }
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<void> _create() => _run(() async {
    final password = await showDialog<String>(
      context: context,
      builder: (_) => const _PasswordDialog(creating: true),
    );
    if (password == null || !mounted) return;
    final backup = await widget.controller.createBackup();
    final saved = await files.save(backup, password);
    if (mounted) {
      setState(
        () => status = saved
            ? 'Backup saved. Keep the file and password somewhere safe.'
            : 'Save cancelled. Your app records are unchanged.',
      );
    }
  });

  Future<void> _choose() => _run(() async {
    setState(() {
      preview = null;
      replaceAccepted = false;
    });
    final bytes = await files.choose();
    if (bytes == null || !mounted) return;
    final password = await showDialog<String>(
      context: context,
      builder: (_) => const _PasswordDialog(creating: false),
    );
    if (password == null || !mounted) return;
    final backup = await files.open(bytes, password);
    if (mounted) setState(() => preview = backup);
  });

  Future<void> _restore() => _run(() async {
    if (preview == null || !replaceAccepted) return;
    await widget.controller.restoreBackup(preview!);
    if (!mounted) return;
    setState(() {
      preview = null;
      replaceAccepted = false;
      status = widget.controller.reminderError == null
          ? 'Backup restored. Saved plans, confirmations, and settings are ready.'
          : 'Records restored. Check reminder status in Settings on this phone.';
    });
  });

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !working,
    child: Scaffold(
      appBar: AppBar(title: const Text('Backup & restore')),
      body: ContentWidth(
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final disabled = working || widget.controller.busy;
            final backup = preview;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                const InfoPanel(
                  'Backups include student names, deployment dates, saved-plan history, reporting confirmations, culmination schedules, coordinator attendance, and settings. Files are password protected. The app does not upload them automatically.',
                ),
                const SizedBox(height: 12),
                _card([
                  _heading('Create a backup', Icons.save_alt_outlined),
                  const SizedBox(height: 10),
                  const Text(
                    'Choose a safe location outside the app, such as Documents or an external drive. Keep a separate copy before replacing or resetting your phone. The password cannot be recovered.',
                    style: TextStyle(color: AppColors.muted, height: 1.5),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: disabled ? null : _create,
                    icon: const Icon(Icons.lock_outline),
                    label: const Text('Create encrypted backup'),
                  ),
                ]),
                _card([
                  _heading('Restore a backup', Icons.restore_outlined),
                  const SizedBox(height: 10),
                  const Text(
                    'Open an .idrbackup file and enter its password to review it. Restore replaces all saved plans, confirmations, culmination records, and settings on this phone; it does not merge them. Create a current backup first if you want to keep these records.',
                    style: TextStyle(color: AppColors.muted, height: 1.5),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: disabled ? null : _choose,
                    icon: const Icon(Icons.folder_open_outlined),
                    label: const Text('Choose backup'),
                  ),
                ]),
                if (working) ...[
                  const LinearProgressIndicator(),
                  const SizedBox(height: 10),
                  const Text('Please wait…', textAlign: TextAlign.center),
                ],
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (status != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: InfoPanel(status!),
                  ),
                if (backup != null)
                  _card([
                    _heading('Review backup', Icons.fact_check_outlined),
                    const SizedBox(height: 12),
                    Text(
                      'Created ${DateFormat('MMM d, yyyy · h:mm a').format(backup.createdAt.toUtc().add(const Duration(hours: 8)))} PHT',
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${backup.plans.length} saved plans · ${backup.confirmationCount} reporting confirmations',
                    ),
                    Text(
                      '${backup.culminationCount} saved culmination records, including coordinator attendance',
                    ),
                    const SizedBox(height: 8),
                    Text('Active plan: ${backup.activePlan?.label ?? 'None'}'),
                    const SizedBox(height: 8),
                    Text(
                      'This phone currently has ${widget.controller.plans.length} saved plans.',
                    ),
                    const Divider(height: 28),
                    const Text(
                      'Reminder settings will be restored. Android notification permission must be allowed on this phone. Existing postponed alerts will be cleared.',
                      style: TextStyle(color: AppColors.muted, height: 1.5),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: replaceAccepted,
                      onChanged: disabled
                          ? null
                          : (value) => setState(
                              () => replaceAccepted = value ?? false,
                            ),
                      title: const Text(
                        'Replace the current records on this phone with this backup.',
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      onPressed: disabled || !replaceAccepted ? null : _restore,
                      icon: const Icon(Icons.restore),
                      label: const Text('Restore and replace records'),
                    ),
                  ]),
                const SizedBox(height: 12),
                const Text(
                  'The original Excel workbook is not included. Keep it separately. A backup is a snapshot; later changes need a new backup. Anyone with the file and its password can restore its student records.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.muted,
                    height: 1.5,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

Widget _card(List<Widget> children) => Card(
  child: Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  ),
);
Widget _heading(String text, IconData icon) => Row(
  children: [
    Icon(icon, color: AppColors.teal, size: 22),
    const SizedBox(width: 10),
    Expanded(
      child: Text(
        text,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
      ),
    ),
  ],
);

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.creating});
  final bool creating;
  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final password = TextEditingController(), repeat = TextEditingController();
  bool visible = false;
  String? error;
  @override
  void dispose() {
    password.dispose();
    repeat.dispose();
    super.dispose();
  }

  void submit() {
    if (password.text.length < 10 || password.text.length > 1024) {
      setState(() => error = 'Use a password with 10–1024 characters.');
    } else if (widget.creating && password.text != repeat.text) {
      setState(() => error = 'The passwords do not match.');
    } else {
      Navigator.pop(context, password.text);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.creating ? 'Protect your backup' : 'Unlock backup'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.creating
                ? 'Use at least 10 characters. Keep the password safe; it cannot be reset.'
                : 'Enter the password used when this backup was created.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: password,
            autofocus: true,
            obscureText: !visible,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Password',
              suffixIcon: IconButton(
                tooltip: visible ? 'Hide password' : 'Show password',
                onPressed: () => setState(() => visible = !visible),
                icon: Icon(
                  visible
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
            onSubmitted: widget.creating ? null : (_) => submit(),
          ),
          if (widget.creating) ...[
            const SizedBox(height: 12),
            TextField(
              controller: repeat,
              obscureText: !visible,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Confirm password'),
              onSubmitted: (_) => submit(),
            ),
          ],
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: submit,
        child: Text(widget.creating ? 'Continue' : 'Unlock'),
      ),
    ],
  );
}
