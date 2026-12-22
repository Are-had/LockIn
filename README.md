# LockIn for Android

LockIn is a personal, offline focus app for Android 8.0 (API 26) and newer. It has three tabs, Home, Schedules and Settings. Version 1 covers quick sessions and weekly rules. It does not collect usage statistics, impose daily budgets or implement strict mode.

## Install on your phone

APKs are kept locally and excluded from Git. If you cloned this repository, follow [Build and test](#build-and-test) first.

1. Copy `LockIn-v1.0.1.apk` from the project root (or `build/app/outputs/flutter-apk/app-release.apk` after building) to Downloads on the phone using USB file transfer. The app ID is `dev.personal.lockin`. The release build uses this computer's Android debug signing key for personal installation. Keep the same signing key for updates. Use a private release key before public distribution.
2. Open the APK in Files. If prompted, allow that file manager to install unknown apps. Install LockIn and turn that installer permission off again.
3. Read the welcome screen and tap **Open Accessibility**. In Android's downloaded or installed services, select **LockIn**, enable **Use LockIn**, read the system warning and confirm if you trust this build. The optional Accessibility shortcut is unnecessary.
4. Some sideloaded apps have [restricted settings](https://support.google.com/android/answer/12623953). If Android offers it and you trust your build, go to **Settings → Apps → LockIn → ⋮ → Allow restricted settings**, then return to Accessibility. Device policy may prevent this. LockIn cannot grant itself access.
5. Return to LockIn. Check **Settings → Accessibility service** for **Connected**. You can turn it off there at any time. No root, device administrator, usage access, battery exemption or separate draw-over-apps permission is required.

Alternatively, with USB debugging temporarily enabled and the computer authorized, use `adb install -r build/app/outputs/flutter-apk/app-release.apk`. Direct the command to the intended phone with `adb -s SERIAL` if several devices are connected.

## Use

- On **Home**, pick **Block apps** and choose distractions. Or pick **Full phone** and choose the extra apps to allow. These lists are saved separately. Use the search field to filter by name or package. Select all and Clear all apply to the entire eligible list.
- Choose a preset or enter 1–1,440 minutes in **Custom**. Tap **Start focus**. An active quick session can be ended with confirmation. Schedules continue independently.
- In **Schedules**, create a named rule, choose its start days and local times, choose apps and optionally enter a reminder. A new rule copies the quick selection, then keeps its own lists. Tap a saved card to edit or delete it. Use the switch to pause it. For Sunday 22:00–07:00, select Sunday. The rule ends Monday morning. Equal times are rejected.
- A block from any active rule wins. An exception in one rule does not override another. The blocking screen combines adjacent or overlapping periods and shows the release time. For a schedule that blocks continuously all week, the estimate rolls forward with the weekly calculation and there may be no gap until you disable a rule.
- In **Settings**, choose system, light or dark appearance, customize the default reminder, edit the quick full-phone list or reset local data. Reset ends active rules and keeps the Android service permission. Uninstall normally through Android Settings.

## How it works

Flutter uses Material 3 and Provider. `lib/model.dart` passes one JSON configuration over the `lockin/native` MethodChannel. Kotlin stores it in private SharedPreferences with Android backup disabled. The release manifest requests no internet permission. App labels and icons are loaded locally using scoped launcher queries. No account, external service, usage history or database is involved.

The native code lives in `android/app/src/main/kotlin/dev/personal/lockin/`.

- `AppCatalog.kt` limits enforcement to visible launchable apps. It excludes LockIn, Home handlers, Settings, dialers, call handlers, known emergency and system packages, input methods and alarm handlers. Non-launchable components are outside the block list. Check any manufacturer-specific essentials before a long session and allow extra apps as needed.
- `FocusService.kt` listens for [window state changes](https://developer.android.com/reference/android/accessibilityservice/AccessibilityService) and uses package identity. It does not request window contents, keystrokes or gestures. Android manages this service independently of the Flutter activity. The service reloads saved rules when Android reconnects it, including after a reboot and unlock when supported.
- `Rules.kt` compares absolute quick deadlines and local weekly windows, with inclusive starts and exclusive ends. It recalculates on relevant window, clock, time zone, configuration and wake events. A timer targets the next boundary while an eligible app is open. Per-second native updates run only while the blocking screen is visible. No exact alarm or periodic background worker is needed.
- `BlockScreen.kt` uses an [accessibility overlay](https://developer.android.com/reference/android/view/WindowManager.LayoutParams#TYPE_ACCESSIBILITY_OVERLAY). Back to Home invokes Android's Home action. This approach avoids polling [usage events](https://developer.android.com/reference/android/app/usage/UsageStatsManager) and running a permanent [foreground service](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start).

### Limits

This is a voluntary focus aid. Android still runs the underlying app. Audio, notifications and picture-in-picture may continue. Brief glimpses, missing or delayed window events, split screen, work profiles, system dialogs and vendor-specific windows can affect coverage. A schedule can cover an already open app if the service has observed it. After a reconnect, switch apps to produce a fresh event. Clock changes affect deadlines. Force-stopping LockIn, revoking accessibility or vendor process restrictions can suspend blocking. Reopen LockIn, verify Connected and re-enable the service if necessary. Test your own phone before relying on full-phone mode.

## Build and test

Developed with stable Flutter 3.35.6, Dart 3.9, Android SDK 36, NDK 27.0.12077973 and Android Studio's JDK 21. Use a compatible Flutter SDK and the generated Gradle wrapper. First builds may need internet access for dependencies. The installed app works offline.

On this Windows machine use `$env:Path = "C:\flutter\bin;$env:Path"` for the current PowerShell session if a different flutter file shadows the SDK. Review any missing Android SDK licenses with `flutter doctor --android-licenses`.

```powershell
flutter doctor
flutter pub get
flutter analyze
flutter test
flutter build apk --release
Push-Location android
.\gradlew.bat :app:testReleaseUnitTest
Pop-Location
```

For a development APK, use `flutter build apk --debug`. Debug builds include Flutter's development tools and networking permission. Use the release APK for daily use.

### Device smoke test

1. Enable the service. Block a nonessential app for one minute and leave LockIn. Open it and check the app name, countdown, release time and reminder. Tap Back to Home. An unrelated app should still open.
2. Reopen the blocked app and wait for expiry. Its overlay should disappear. Reopen LockIn and check the remembered selection.
3. Try Full phone with one explicit exception. Verify the exception, Home, Settings and the dialer remain usable. Do not place an emergency call for testing.
4. Set a short scheduled rule to start with the target app foregrounded. Check start and expiry, then repeat across screen lock, reboot and overlapping rules. Verify behavior on the intended device because Android builds differ.

## Logo update (1.0.1)

The current APK is `LockIn-v1.0.1.apk`. Its SHA-256 checksum is `663C820D170F12AF6E0B67F763E2F602CACA6CC6E69A0EFB24F2570C306B0728`. It uses the same package and signing certificate as 1.0. Install it over the previous version to keep your data.

The launcher, splash screen, welcome page, Home and native blocking screen use the root `lockin.png`. Flutter bundles the original PNG and Gradle prepares the Android resource automatically. Flutter analysis and all three Flutter tests passed. The emulator checks and screenshot below refer to 1.0.

## Verification of version 1.0

The original local `LockIn-v1.0.apk` is a universal release build, signed with the local debug key for sideloading. Android's apksigner verified its APK Signature Scheme v2 signature. Its SHA-256 checksum is `41648EE16126692B4DE20B02388B6137CEF52116E3F09A2532941346FD888D95`. Rebuilding may change the checksum.

Flutter analysis reported no issues. Three Flutter tests and four Kotlin JUnit tests passed. The Kotlin tests were run directly with Gradle's bundled compiler and JUnit. The optional debug build was stopped during dependency downloads. All device checks used the installed release build.

On a temporary Android 36.1 x86-64 emulator with Accessibility enabled via ADB, a two-minute Files block persisted after leaving LockIn. [The overlay](docs/blocking-screen.png) showed the name, countdown, release time and reminder. Back to Home returned to the launcher. Reopening Files restored the block and the overlay cleared automatically at expiry. Full phone allowed Files when selected as an exception. With a weekday full-phone schedule active, Settings and the dialer were accessible, Chrome was blocked and disabling the schedule restored Chrome. No calls were placed.

The emulator had slow app launches and system timeouts during initial checks. Allow time for window changes on a heavily loaded device. Physical phones, reboot recovery and overnight transitions were not device-tested. Automated tests cover overnight and daylight-saving calculations.
