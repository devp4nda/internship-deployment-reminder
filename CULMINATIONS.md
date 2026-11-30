# Culmination activities — 0.7.0 / build 8

One activity is derived per existing deployment group (normalized HTE, setting, exact deployment dates). Rotation numbers do not split a group. Its initial end-date suggestion is explicitly unconfirmed; no student completion or coordinator attendance is inferred. No additional Excel sheet, account, external calendar, or Android permission is required.

## Coordinator workflow

Home shows actionable activities today and in the next seven days. Schedule retains List/Calendar, defaults to All activities, and supports activity type, institution, setting and culmination-status filters. Deployment markers and celebration markers are distinct. Group rosters and student timelines link to the same group-level activity.

Confirm the suggested date or set another date and optional PHT time. Choose attendance intention (Undecided, Planning to attend, Not attending). On the confirmed date or afterward, optionally record Attended or Did not attend. Changing a schedule with a saved outcome requires acknowledgement before clearing that outcome. Cancelled activities and declined attendance remain accessible; saved-plan history is read-only. Neither event edits nor coordinator attendance alter deployment dates, identities, reporting timestamps, gaps, or internship-hour certification.

## Reminder rules

The existing morning summary includes starts, confirmed culminations, and separately labeled unconfirmed schedule prompts for today and tomorrow. It can run on culmination-only days. Empty days, past events, inactive plans, cancelled activities, declined attendance, and recorded outcomes are excluded. No overdue attendance follow-up, seven-day alert, or separate timed event alert is added. Master reminders and the default-on culmination switch both apply; morning time remains editable (initially 7 AM PHT). Entered event time is informational.

Notification text excludes student names. Tapping opens the corresponding deployment and culmination entries. Snooze uses the existing delay and fresh stored eligibility. Event/preference changes invalidate obsolete morning notifications and snoozes. Boot/app/time-zone rescheduling uses the active private projection and Asia/Manila; delivery remains inexact and subject to Android permission and power restrictions.

## Persistence and compatibility

SQLite schema 2 adds `culminations(plan_id, group_key, payload)` with a composite primary key and plan foreign key. Version 1 upgrade is additive. Suggestions are derived; explicit user changes create records. Saving a record and reminder projection is transactional. Only active plans are editable. Existing assignment/group IDs and the Educational UMTC presentation alias are retained.

Replacement review lists saved activities carried forward and previous records needing review. Carryover requires identical group key AND student-assignment membership. Changed groups start unconfirmed; previous schedules and attendance remain in the archived snapshot.

Encrypted backup JSON payload version 2 includes culmination records for all plans and the reminder switch. The encryption envelope remains version 1 (existing AES-GCM format). Version 1 payloads restore with no saved activity records and default-on culmination reminders. Older applications reject payload 2 instead of discarding event metadata. Validation checks plan/group references, uniqueness, states, dates, times, and timestamps. Restore replaces all four tables atomically, with alarm/notification state regenerated rather than copied.

## Verification boundaries and phone checklist

Automated tests cover the additive migration callback/SQL contract, domain transitions, transactional fake-SQLite storage, replacement, backups, notification navigation, Flutter screens, and real JVM alarm-rule/crypto code. The recording database and mocked platform channels do not verify actual Android SQLite or document-provider behavior.

On a physical phone: update without uninstalling; confirm old records persist; review and confirm a suggestion; change dates/intention; verify a day-before and same-day summary and its Schedule link; verify Not attending/cancellation suppress reminders; record/correct attendance; replace a plan; review archived records; create/restore a new backup and restore an older backup. Check restart/reboot and permissions. These phone checks are pending unless separately documented as performed. No routine emulator run is required.
