# Codebase Refactor Review

Reviewed October 18, 2026. Application version remains 0.4.0+4.

## Review scope

Reviewed the Flutter domain models, workbook importer, SQLite storage, controller,
reminder bridge, screen data flows, Android Java/Kotlin reminder implementation,
manifest/build configuration, local development scripts, and automated coverage.
Generated code, dependencies, SDK files, private workbooks and device databases
were outside the refactor.

Nine application-owned source files were changed where there was a concrete
benefit. Existing screen layouts, deployment rules, notification contents and
timings, file formats, and SQLite schema remain the same.

## Changes and reasons

| Area | Change | Benefit |
| --- | --- | --- |
| Plan models | Own immutable assignment/rule lists and lazily build deployment, student and institution indexes once per plan. | Repeated screen rebuilds reuse derived data; caller list edits cannot silently invalidate it. |
| Student timelines | Reuse one calendar-day snapshot per plan, cache derived timeline fields, and select the previous placement in one pass. | Removes repeated grouping/sorting/scans. Date rollover and replacement plan objects receive fresh snapshots. |
| Cache ownership | Use weak plan keys and replace each plan's prior day entry. | Cache storage does not grow with every visited date or keep otherwise unused plan objects alive. |
| Schedule calendar | Aggregate daily counts and setting dots in one pass. | Avoids scanning all groups separately for each calendar cell. |
| Directory search | Normalize the query once per search rebuild. | Avoids repeating the same query normalization for each student and placement. |
| Workbook validation | Reuse plan indexes and one canonical deployment-group identity function. | Removes duplicate grouping/identity logic while retaining the existing validation rules and saved IDs. |
| Reminder preferences | Use a shared copyWith operation in import activation and Settings. | Reduces duplicated field copying; false, midnight and untouched custom preferences are preserved. |
| SQLite writes | Batch activation/carryover and confirmation changes inside their existing transactions, without requesting unused operation results. | Reduces individual platform calls; conflict-ignore behavior preserves earlier reporting timestamps. |
| Android reminder planner | Find the earliest future morning candidate in one pass rather than allocating and sorting all candidate dates. | Changes selection from O(G log G) to O(G), preserving the original date rules. |

The working Android receiver and Kotlin bridge retain their existing file
structure. IDE settings, Gradle configuration, SDK versions and packages were not
changed as part of this refactor.

## Verification

- Static analysis: clean after final formatting.
- Flutter tests: 48 passed, including all existing 38 tests and 10 new domain and storage regression tests.
- Android reminder tests: 8 passed, including 300 deterministic comparisons with the original scheduling rules.
- Debug APK packaging: succeeded using scripts/flutter.ps1 build apk --debug --no-pub.
- APK inspection found no bundled .xlsx, .xls, .db, .sqlite or .csv files.
- No emulator was launched and no app was installed on the phone.

New tests cover immutable snapshots, date rollover, replacement plans with the
same identifier, nested overlaps, worker-isolate transfer, serialization,
preference edits, activation failure rollback, archived records and original
reporting timestamps. Storage tests use a recording implementation of the public
SQLite API contract; they do not replace physical-phone testing of SQLite.

## Measured calculation improvement

A standalone Dart benchmark compared the saved original source with the new
source using 300 fictional students and 1,200 assignments. After warm-up, each
of five rounds performed 120 equivalent group/student-timeline queries.

| Median per 120 queries | Time |
| --- | ---: |
| Original calculations | 682.923 ms |
| Refactored calculations | 1.112 ms |

Result checksums matched. This measures repeated domain calculations on this
Windows laptop, where the new cache can reuse unchanged results. It is not a
measurement of Android frame rate, cold import time, notification reliability,
battery usage, or overall app speed. The cache retains additional derived data
per plan in exchange for avoiding repeated computation.

The benchmark, raw timings, test logs and source change manifest are in
work/codebase-refactor-20261018 under the original development workspace.

## Recovery and practical limits

The source-only recovery snapshot is:
C:/Users/USER/Documents/Codex/2026-10-15/use-this-project-brief-as-context-2/work/codebase-refactor-20261018/source-before-refactor.zip

It contains the pre-refactor application code and configuration. It does not
contain phone databases, imported workbooks or signing keys. The previous
v0.4.0 preview APK was not overwritten.

The updated debug APK is:
C:/Users/USER/Documents/Codex/2026-10-15/use-this-project-brief-as-context-2/outputs/InternshipDeploymentReminder/build/app/outputs/flutter-apk/app-debug.apk

The existing file_picker Kotlin compatibility warning remains non-blocking for
the current build. VS Code's previously diagnosed Java project-index problem is
an IDE issue and is separate from this refactor. Real-device confirmation,
persistence and reminder delivery remain appropriate checks before distribution.
