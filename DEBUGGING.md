# Debug and test from VS Code

Open the sibling `InternshipDeploymentReminder-local.code-workspace` file. It configures this laptop's Flutter SDK, Android SDK, Java, and package caches without changing global PATH. The phone-specific launch configuration and machine paths are kept in that local workspace file, outside reusable app source.

The Dart and Flutter extensions are installed. SDK licenses are accepted. Open a **new** terminal after loading this workspace so `flutter`, `dart`, and `adb` receive the configured terminal PATH.

The current redesign is **v0.4.0+4**, with locally bundled Inter typography. For routine changes, run static analysis and automated tests, then review the interface on the Android phone when needed. Do not launch or rebuild in the emulator after every change. Reserve emulator sessions for an explicit request or a specific issue needing device-level investigation; the emulator configuration remains unchanged.

## Run on your USB phone

1. Connect the phone with a data-capable USB cable. Enable USB debugging in Developer options and allow this computer on the phone.
2. Open **Run and Debug** in VS Code (`Ctrl+Shift+D`).
3. Select **Android phone (USB)**. This local profile targets the connected phone directly.
4. Press **F5**. VS Code builds, installs, and starts the debug app. The prelaunch task checks that a USB phone is authorized.
5. Import your own validated workbook and review it before activation. Reminders turn on with the imported plan; allow Android notifications when prompted.

If the app is already running in debug mode from the connection check, select **Attach to running USB app** and press **F5** to attach VS Code. Use **Android phone (USB)** when you want a new build and launch.

Set a breakpoint by clicking beside a line number in `lib/main.dart`, then perform the related action on the phone. Variables, call stacks, and debug output appear in VS Code. Press F5 to continue. Use the debug toolbar's stop button to end the session.

**Hot reload:** save a changed Dart file with `Ctrl+S`; this workspace reloads manually saved changes during a debug session. Use Hot Restart if startup code or initialization changed. Native Android configuration changes need a full stop and restart.

For the first phone review of this redesign, stop any existing debug session and press F5 to install the updated app and bundled font. The preview APK is named `InternshipDeploymentReminder-0.4.0-preview.apk`. Settings changes now save immediately; there is no separate Save button. Check the grouped reminder controls, snooze presets/custom duration, long-gap selections, and dedicated Plan history list alongside the main tabs.

If you change phones, choose the new device in VS Code's status bar and use the generic **Android development** profile, or update the local workspace's phone profile. Device identifiers are not stored in the app's source launch file.

## Run on the local Android emulator

The official Android Emulator and an Android 15 (API 35) x86_64 system image are installed in the existing local SDK. The virtual phone is named **Internship Android 15** (`Internship_API35`), using a Pixel 5 display profile, four CPU cores, and 4 GB of RAM. Android's acceleration check confirmed that Windows Hypervisor Platform is usable; no Windows feature changes or restart were needed.

Setup verification: emulator boot, Flutter device discovery, the Windows PowerShell prelaunch helper (including reuse of the running emulator), debug APK installation, Dart VM service connection, and hot reload succeeded. The original demonstration has since been removed. The VS Code JSON files and helper scripts passed configuration/syntax checks; use the F5 workflow below to start an IDE-managed session.

1. Open `InternshipDeploymentReminder-local.code-workspace`. If it was already open when setup changed, use **Developer: Reload Window** once so the Flutter extension reads the new emulator environment. Save any current edits first.
2. Open **Run and Debug** (`Ctrl+Shift+D`).
3. Select **Android emulator (local)** and press **F5**.
4. The prelaunch task opens the virtual phone if necessary, waits for Android to finish booting, then launches the Flutter app. It reuses this same emulator when it is already running.
5. Import your own validated deployment plan. Save a Dart change for hot reload; use Hot Restart for changes to initialization. Native Android changes require a full stop and F5 restart; new bundled assets may also need a restart.

This profile targets `emulator-5554` and does not run the USB-phone check. Keep using **Android phone (USB)** for the physical phone. The generic **Android development** profile uses the device selected in VS Code's status bar; it no longer requires a physical USB phone.

To start the virtual phone without launching the app, use **Terminal → Run Task → Android: start emulator**. Stop debugging to end the Flutter session. Close the virtual-phone window when you want to stop the emulator; its app data is retained for next time. The first boot can take a few minutes, while later boots can use a saved snapshot.

The emulator tools and system image are under the chat workspace's `work/tooling/android-sdk`; virtual-phone data is in `work/android-avd`, with emulator settings in `work/android-emulator-config` and startup logs in `work/emulator-runtime`. All are outside application source, tests, and assets. Nothing imports a real workbook automatically. No Android Studio editor or additional VS Code emulator extension is required for this setup.

For a manual check in a **new** local-workspace terminal:

```powershell
flutter emulators
flutter devices
```

If another emulator already occupies port 5554, close that virtual phone before using this dedicated profile. The helper refuses to reuse a different virtual phone. If a future Windows change disables acceleration, enable **Windows Hypervisor Platform** through **Turn Windows features on or off**, restart Windows, and retry; do not disable Windows security features to work around this.

References: [Android Emulator](https://developer.android.com/studio/run/emulator-commandline), [Windows acceleration](https://developer.android.com/studio/run/emulator-acceleration), and [Dart Code launch profiles](https://dartcode.org/docs/launch-configuration/).

## Run or debug automated tests

The current tests run on the laptop without an Android phone:

- In **Run and Debug**, select **Flutter: Debug all tests**, then press **F5**.
- Select **Flutter: Debug schedule screen test** to inspect the list/calendar interaction.
- In a `test/*_test.dart` file, use the **Run** or **Debug** links above individual tests.
- Use **Terminal → Run Task → Flutter: verify** to run the suite without breakpoints.

All 38 Flutter tests pass and static analysis is clean for v0.4.0+4. The suite covers the model, importer, schedule, gaps, student flows, management flows, import defaults, permissions, and confirmation behavior, including all four main tabs and management screens at 320 dp with 200% text. The project also contains 8 Android reminder-rule tests. These checks do not replace physical-device checks for file selection, persistence, battery restrictions, and reboot behavior.

The redesign's debug build was launched for a temporary in-memory synthetic-data check on the emulator. No real workbook was imported and no update was installed on the physical phone during that check. Future routine edits do not require repeating that emulator launch.

During setup, the debug APK was installed on the authorized USB phone, launched successfully, and connected to Flutter's VM service. A hot-reload request completed successfully. The setup check imported no workbook or student records.

## Terminal commands

In a new workspace terminal:

```powershell
flutter devices
flutter run --debug
flutter test
```

If you use the original terminal, the helper still provides the local environment:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/flutter.ps1 devices
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/flutter.ps1 run --debug
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/flutter.ps1 test
```

## Connection issues

- **Unauthorized:** unlock the phone and allow the USB debugging authorization prompt.
- **No device:** try a data-capable cable, another USB port, and File transfer mode on the phone.
- **Offline:** reconnect the cable and authorize the computer again.
- **Wrong target:** use the phone profile instead of Windows or Edge.
- **SDK commands missing:** open this local workspace and create a new terminal. If required, use `Developer: Reload Window` to refresh the extension environment.

Original workbooks remain outside source and tests. Select a private workbook only through the application's import flow after separate validation. This debug setup does not import any student records.

References: [Flutter's VS Code debugging guide](https://docs.flutter.dev/tools/vs-code), [Dart Code launch configurations](https://dartcode.org/docs/launch-configuration/), [Dart Code hot-reload settings](https://dartcode.org/docs/settings/#dartflutterhotreloadonsave), and [Android USB debugging setup](https://developer.android.com/studio/debug/dev-options).
