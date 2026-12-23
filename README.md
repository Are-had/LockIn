# LockIn

LockIn is an offline Android app that helps you focus. Pick the apps and duration, then follow the countdown and your personal reminder. In **Full phone**, pressing Home brings up LockIn with calls and your allowed apps. Add protected apps like Clock as shortcuts. LockIn settings stay locked during Full phone.

<p align="center">
  <img src="docs/home.png" width="23%" alt="Choose apps and a focus duration">
  <img src="docs/focus.png" width="23%" alt="Countdown, reminder and session progress">
  <img src="docs/full-phone.png" width="23%" alt="Full phone with Clock, Files, Maps and the three focus shortcuts">
  <img src="docs/blocking-screen.png" width="23%" alt="A blocked app and its unlock time">
</p>

- [Schedule focus periods](docs/schedules.png), start a morning detox or take ten seconds to decide why you’re opening an app.
- [Check weekly usage](docs/statistics.png) and set daily app limits. All data stays on your device.
- Take one 30-minute pause per day from Settings. Ending early resumes active rules and uses the day’s pause. Strict mode adds a 60-second wait. Daily limits still apply.

## Get started

Build with `flutter pub get` and `flutter build apk --release`. Install `build/app/outputs/flutter-apk/app-release.apk` on Android 8 or later. This personal build uses your local debug signing key.

Enable **Accessibility** for blocking and **Usage access** for screen time and limits. Android launchers and battery restrictions can affect the Full phone screen. No accounts, ads or servers.
