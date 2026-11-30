# Manual backup and restore

Version 0.5.0 adds **Settings → Local storage & data integrity → Backup & restore**.

**Version 0.7.0 compatibility:** New exports use JSON payload version 2 and include saved culmination dates/times, attendance intention/outcomes, archived activity records, and the culmination-reminder preference. The encrypted binary envelope stays at version 1. This app reads payload versions 1 and 2; older backups restore without saved culmination records, with unconfirmed end-date suggestions derived afterward. Older apps reject version 2 payloads. SQLite schema 2 adds a fourth table, `culminations`; export and replacement restore include all four tables transactionally. No source deployment plan or device alarm state is added to the backup.

Create a backup, enter the same password twice (10–1024 characters, including spaces), and choose a destination with Android's file chooser. Save a copy outside the phone before resetting or replacing it. No external service receives the file automatically. A cloud location is used only if the user selects it in Android's chooser.

Restore opens any selected `.idrbackup` file, asks for its password, authenticates and validates it, and shows its creation time, saved-plan count, confirmation count, and active plan. The user must acknowledge replacement before proceeding. Restore replaces every saved plan, confirmation, and preference on the receiving phone; it does not merge snapshots. Cancel or create a current backup first to keep existing records. The password is not saved or recoverable.

## Included and excluded

- Includes all active/archived plan snapshots and source rules, unchanged plan/assignment identities, original import and reporting timestamps, active-plan selection, reminder enablement/times/snooze preference, and long-gap threshold.
- Excludes the original workbook file, Android notification permission, pending notifications, postponed alerts, device alarm state, and application code. Reminder data is derived again from the restored active plan. Android permission is checked/requested on the receiving phone.
- Backups contain student information. Anyone with both the file and password can restore it. Backup copies do not update themselves; create a new one after important changes.

## Format and implementation

The versioned binary envelope uses Android/JCA AES-256-GCM with a 128-bit authentication tag, a random 16-byte salt, and a provider-generated 12-byte nonce. A password-derived key uses PBKDF2-HMAC-SHA256 with 600,000 iterations. The complete envelope header is authenticated. No device-bound keystore secret is used, so the password works on another supported Android phone. Standard cryptography implementations are used, without a new package dependency.

Envelope v1: ASCII `IDRBACKUP` (9 bytes), version byte `1`, salt (16), nonce (12), ciphertext and tag. The encrypted UTF-8 JSON has format `internship-deployment-reminder`, version `1`, `createdAt`, `plans`, nullable `activePlanId`, `confirmations` keyed by plan and assignment IDs, and `settings`. Device-specific preferences are explicitly excluded rather than exported wholesale. Maximum plaintext is 24 MiB; files have an additional 54 bytes. Schema bounds include 250 plans and 100,000 assignments. Future incompatible formats fail with an update suggestion instead of guessing.

Export reads the three SQLite tables in one transaction. Restore validates every reference/type/date and supported preference range before any write, then replaces the three tables and writes the reminder projection in one transaction. Failures roll back the complete replacement. A persistent restore flag clears old postponed alerts and visible deployment notifications even when the restored plan ID is unchanged; it stays pending if reminder setup fails and is retried on a later refresh. The reboot receiver also honors it. Restoring records is independent of notification permission success.

Plaintext is held in memory, not written to disk or a file-picker cache. Only encrypted files are read/written through Android's document chooser. Reads are bounded while streaming. Saving explicitly truncates the selected document and verifies its encrypted contents by reading them back before reporting success. No broad storage permission is requested. `.idrbackup` is excluded from source control; real backups, workbooks, and phone databases must remain outside source and test assets.

## Verification

Automated checks cover snapshot round trips and validation, active and archived timestamps, transactional rollback after deletion/insertion, empty restores, controller state and permission failure/retry, password confirmation/cancellation, preview acknowledgement, and narrow layouts with large text. JVM tests exercise actual encryption/decryption, Unicode passwords, fresh randomness, wrong passwords, modified/truncated/appended files, and size limits.

**Local checks (2026-10-18):** Static analysis is clean; all 71 Flutter tests and all 12 app Android unit tests pass (8 reminder tests and 4 encryption tests). The optimized Android APK builds successfully. Version 0.5.0, build 5, keeps the existing application ID and the same signing certificate as the previous private preview. No workbook, phone database, or backup file is bundled in the APK. The build remains a development-signed private preview.

Before relying on the feature, check the system file chooser and real SQLite persistence on an Android phone: create a backup, change a confirmation and settings, restore the backup, restart the app, and verify the original records and history return. Repeat on another phone or a fresh installation, allow notifications, and send a test alert. A wrong password or damaged backup must leave existing records intact. No routine emulator launch is required.
