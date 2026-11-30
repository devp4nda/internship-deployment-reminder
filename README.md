# Internship Deployment Reminder

A Flutter Android development preview for reviewing internship deployments and recording arrivals. Normal use is offline: Excel import, schedules, confirmation records, and reminders live on the phone. There is no account, backend, analytics service, or OpenAI API dependency.

Current preview version: **0.7.0+8**. Culmination activities add unconfirmed end-date suggestions, editable confirmed dates/optional times, coordinator attendance, and day-before/same-day prompts in the morning summary. See [CULMINATIONS.md](CULMINATIONS.md). The HTE display alias `Educational UMTC` and the four-required-sheet import contract remain intact.

## Current implementation

- Home puts student rotation-gap monitoring first, followed by deployments today, upcoming groups within seven days, and past groups awaiting confirmation. Tap either gap count to open its filtered student directory.
- Schedule offers list and month calendar views, with setting and HTE filters. Selecting a calendar day shows that day's groups.
- Search students by name, institution, or setting. Directory cards show the next scheduled deployment, a countdown, and the full gap before it. Each card opens a detailed rotation timeline with gap separators and links to the original deployment rosters.
- Student filters cover all students, students between scheduled rotations, deployments within seven days, current long gaps, and schedule overlaps requiring review. Dates describe the plan and never certify attendance or completion.
- A full gap excludes both placement boundary dates: `next start - previous end - 1`. Long-gap monitoring starts at 14 days and can be changed to 7, 14, 21, or 28 days in Settings; the choice is saved privately on the phone. Only students currently between rotations contribute to Home's long-gap count.
- Groups use HTE, setting, start date, and end date as identity; rotation numbers do not split otherwise identical groups.
- Confirm remaining group members or individual students; clear confirmations to correct an accidental selection. Partial arrivals show the confirmed count. Confirming remaining members preserves existing reporting timestamps.
- Excel import runs in an isolate, previews validation and replacement changes, and activates only after review. The previous plan and its confirmations remain in saved-plan history.
- Settings opens a dedicated saved-plan list distinguishing the active plan from archived plans. Saved schedules and rosters open read-only with their original reporting confirmations.
- Settings → Backup & restore creates a password-protected `.idrbackup` file containing all saved plans, original reporting timestamps, the active-plan selection, and reminder/gap settings. Restore validates and previews the snapshot before an acknowledged replacement in one SQLite transaction. Device permissions and postponed alerts are not transferred. See [BACKUP.md](BACKUP.md).
- Unchanged assignments can carry confirmations forward. Changed confirmed assignments are highlighted and keep their original confirmation in the old plan.
- Activating an imported or replacement plan enables morning deployment summaries and requests Android notification permission. The initial summary time is 7 AM Manila time; saved custom timings are preserved. Reminders can be disabled in Settings.
- One morning notification summarizes groups starting today and tomorrow. Days with neither are skipped. Notifications omit student names and offer View schedule and Remind later (60 minutes initially, editable).
- Optional reporting follow-up is off initially, with an editable 5 PM time. It reviews started groups with unconfirmed reporting records, includes partial arrivals, and stops for a group once everyone is confirmed reported. These alerts do not mean absence or academic delay.
- Grouped Settings cards save changes immediately. Snooze presets are 30, 60, and 120 minutes, with a custom duration of 5–1440 minutes; the long-gap threshold has separate selection controls. Notification permission status, test alerts, and a privacy-conscious notification preview are available alongside these controls.
- An Android receiver reads the latest private plan/confirmation state when each alarm is delivered, then schedules the next relevant morning or follow-up. This works while the Flutter UI is closed. Boot, app replacement, and clock/timezone changes rebuild the alarms. Delivery uses inexact alarms and Manila time.
- The built-in demonstration and its generator have been removed from the application. Startup removes only saved plans explicitly marked as legacy demos; imported plans and their confirmations are preserved. Synthetic fixtures exist only for automated verification.

This is a development build. Android permission behavior, file picking, SQLite persistence, notification delivery, reboot recovery, power restrictions, and force-stop behavior still need real-device testing.

The redesign follows the supplied Stitch screens with a gap-first Home layout, coordinated schedule modes, student directory and timeline, grouped Settings cards, consistent setting colors, teal/mint controls, and white cards on a pale blue-white background. Deployment roster, import review, and saved-plan history follow the same visual system. Inter typography is bundled locally in `assets/fonts/Inter.ttf`, with its Open Font License in `assets/fonts/OFL.txt`; fonts require no runtime network access. Layouts adapt for narrow phones and larger text. Reporting times, supervisors, duty hours, phone contacts, and student profile fields such as year level are not structured fields in the current importer/model, so the design's examples are not displayed as app data. Reminder delivery time is separate from placement reporting time. Source rules remain available for review; narrative rules are not converted into duty schedules.

## Supported workbook layout

Required sheet roles:

1. `Student Rotation`
2. `Assumptions and Rules` (also accepts `Assumptions`)
3. `Capacity Audit`
4. `Proposed Plotting`

Only these four sheet roles are required. `January Target` and all other planning sheets are optional and are not imported or validated. Headers may follow titles or blank rows. Each required role must match exactly one sheet (case and whitespace are normalized); merely including the sheets does not bypass data validation.

`Student Rotation` must contain `Student` or `Student name`, optionally `Student ID`, and `1st Setting`, `1st HTE`, `1st Start`, `1st End` through the fourth rotation. `Rotation 1 Setting` and corresponding numbered field labels are also supported. Each student must have one Clinical, Counseling/Counselling, Educational, and IO assignment. Future students and dates are data, never compiled into the app.

The current cross-sheet adapter supports a Capacity Audit table with `Setting`/`Category`, `HTE`, `Start`, `End`, `Assigned`, and `Capacity`; audit rows split by rotation are summed for comparison. Proposed Plotting uses a `Date` matrix with institution headers and roster text blocks containing `MMM d, yyyy to MMM d, yyyy`, followed by student names. Repeated rosters across dates are accepted. Other future workbook formats need an adapter rather than silent guessing.

Dates support Excel's 1900/1904 systems, ISO dates, month-name dates, and explicit `M/d/yyyy` text. Invalid dates, missing cached date/count results, duplicate identities, overlapping rotations, capacity excesses, and cross-sheet roster/date disagreements block activation. Unknown layouts block activation. Imported dates are never rescheduled. Narrative rules are shown for human review.

Validation does **not** reproduce Excel's calculation engine or automatically interpret all workday, holiday, daily occupancy, or turnover exception rules. Batch capacity and roster checks are independent of spreadsheet `PASS` labels. Documented exceptions are visible for review; this first adapter does not automatically approve or waive a blocking discrepancy.

If Student ID is absent, identities use exact names after whitespace and case normalization. Duplicate identities block import; spelling changes do not inherit confirmations. HTEs only receive whitespace/case normalization; institution aliases are not automatically merged. Confirmation denotes reporting to a placement, not completion of internship hours. Placement postponement/cancellation workflows remain future decisions.

## Local development

Open this folder in VS Code. The sibling `InternshipDeploymentReminder-local.code-workspace` configures this machine's workspace-local Flutter SDK. Dart/Flutter extensions are recommended by the project. VS Code tasks run analysis, tests, and Android builds.

For USB phone or local Android emulator debugging, F5 launch profiles, hot reload, and test debugging, see [DEBUGGING.md](DEBUGGING.md). The **Android emulator (local)** profile starts the configured virtual phone automatically; it keeps virtual-device data outside the app source.

Routine changes are checked with static analysis and automated tests. Visual review is primarily on the user's Android phone; do not launch the emulator after every change. Use an emulator when explicitly requested or when a specific issue needs device-level investigation.

From this project directory in PowerShell:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/flutter.ps1 doctor -v
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/flutter.ps1 analyze
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/flutter.ps1 test
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/flutter.ps1 build apk --debug
```

The helper uses tools in the enclosing chat workspace's `work/tooling` directory. Elsewhere, install Flutter, JDK 17, and an Android SDK, expose `flutter` on PATH, then run `flutter pub get`, `flutter analyze`, `flutter test`, and `flutter build apk --debug`. The pinned `pubspec.lock` records resolved dependencies. Android configuration uses compile/target SDK 36 and minimum SDK 26 (Android 8.0). The provisional application ID is `com.example.internship_deployment_reminder`.

Build output: `build/app/outputs/flutter-apk/app-debug.apk`. Debug signing is for local testing. Distribution signing, store publication, repository ownership, final branding, and portfolio attribution have not been finalized.

### Current verification (0.7.0, October 25, 2026)

All 97 Flutter tests and 17 app Android JVM tests pass (8 existing reminder tests, 5 culmination reminder tests, 4 crypto tests). The additive database-upgrade callback and schema are covered; an additional synthetic in-memory SQLite check verifies preservation, uniqueness, foreign keys, rollback and cascade behavior. These checks do not prove Android SQLite, document chooser or notification delivery on a phone. See [CULMINATIONS.md](CULMINATIONS.md) for the acceptance checklist. No real student plan or phone database was used and no emulator was launched for this feature.

### Historical 0.4.0 redesign checks

Both the normal debug build and the optimized release preview for v0.4.0 built successfully. The preview's signing certificate matches v0.3.0 for an in-place update. Its APK contains the Inter font/license and no workbook/database files or synthetic verification records. No app update was installed on the physical phone during this redesign.

The v0.4.0 preview APK is named `InternshipDeploymentReminder-0.4.0-preview.apk` and uses the local development signing key for Android 8.0+. Static analysis is clean and all 38 Flutter tests pass, including the four main tabs and management screens at 320 dp with 200% text. The project also includes 8 Android reminder-rule tests. A debug build was launched on the emulator with temporary in-memory synthetic verification data; no real workbook or phone installation was used for this redesign check. Earlier reminder-delivery, persistence-migration, and plan-preservation checks also used synthetic records. Physical-phone review of the redesign and checks for permissions, notification delivery, battery restrictions, and reboot behavior remain necessary.

The local SDK was bootstrapped from the official Flutter 3.47.5 source archive with matching engine artifacts after bundle downloads failed. Its local Git revision represents a reconstructed SDK snapshot, not an upstream Flutter commit. Android tools and JDK were downloaded separately; no Android Studio installation or global PATH change was required.

The pinned file-picker plugin currently triggers a Flutter compatibility warning about Kotlin migration. The current SDK builds it using Flutter's generated compatibility flags. Review this dependency before upgrading the Flutter SDK. Debug builds include network permission for Flutter development tools; the main application manifest requests no network permission.

## Phone testing

Install the debug APK on a test Android phone or connect it with USB debugging and run `scripts/flutter.ps1 run`. Import your privately held, validated workbook and review findings before activation. The app no longer provides a demonstration plan. Verify list/calendar consistency and group/individual correction with your own deployment plan. Keep real records out of screenshots and source control.

Reminders turn on during plan activation; approve Android notification permission. Settings provides a test-notification button, an editable morning time, optional confirmation follow-up, its time, and snooze duration. Settings changes save immediately. Check a near-future summary, its schedule link, snooze, confirmation cancellation, reboot restoration, replacement cancellation, and app relaunch. Android alarms are deliberately inexact and may be delayed; delivery is not guaranteed while the phone is off, force-stopped, or restricted by power management. Use a full stop/restart when installing this redesign so the bundled font is loaded, and after any native Android changes.

## Data separation

Real workbooks remain outside this source folder. The importer does not bundle or write a source copy of the selected workbook. The file picker's temporary cache is cleared after import when supported. Imported plans, confirmations, preferences, and a compact reminder projection live in the application's private SQLite database. Android alarms use that projection and current confirmations without exposing names in notification text. No application records are written into this project.

Automatic Android backup and device transfer are disabled in the manifest and extraction rules. Manual password-protected backup/restore is available, including saved culmination schedules and coordinator attendance. Local storage is not an absolute security guarantee, and uninstalling removes app records. Keep the original deployment plan and an encrypted backup separately.

`.gitignore` excludes workbooks, database files, private folders, exports, build output, and signing secrets. Automated tests use synthetic data only; the app has no built-in fictional plan. Never add student records to source, screenshots, test fixtures, issue reports, or portfolio materials. Public repository creation and publication are outside the current scope.

## Source map

- `lib/domain`: assignments, grouping, replacement comparison, summary/follow-up selection, and student gaps.
- `lib/data`: bounded OOXML reader, workbook validation, transactional SQLite storage.
- `lib/services`: Android local notification integration.
- `lib/ui/design.dart`: shared colors, locally bundled Inter typography, and components.
- `lib/ui/home.dart`, `schedule.dart`, and `students.dart`: dashboard, list/calendar, directory, and rotation timeline.
- `lib/ui/management.dart`: deployment roster, import review, immediately saved Settings, saved-plan list, and read-only history.
- `lib/app_controller.dart`: active plan, confirmation actions, and reminder reconciliation.
- `lib/main.dart`: application shell, navigation, workbook selection, and first-launch import screen.
- `assets/fonts`: bundled Inter font and its Open Font License.
- `test`: import edge cases, date handling, grouping, partial status, revision carryover, digests, schedule interactions, management flows, and narrow-screen/large-text checks.

Implementation references: [Flutter Android setup](https://docs.flutter.dev/platform-integration/android/setup), [notification plugin setup for pinned version](https://pub.dev/packages/flutter_local_notifications/versions/19.5.0), and [Android backup rules](https://developer.android.com/identity/data/autobackup).
