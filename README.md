# WayToWard
An offline-first indoor navigation app in development with Flutter, designed to guide hospital visitors from the entrance to the right ward

## Milestone 1

The app opens a fictional floor plan. Drag to pan, pinch to zoom, and tap **Reset view** to restore the centered floor.

The floor geometry lives in `assets/demo.svg`. The Flutter text labels in `assets/demo.json` use center points in the SVG viewBox coordinate system. Those coordinates have no physical units.

### Android

With Flutter and the Android toolchain installed, start an Android emulator or connect a device with USB debugging enabled. With one Android target available, run from the project root in PowerShell.

```powershell
flutter pub get
flutter run -t lib/main.dart
```

If Flutter prompts for a device, select the Android target. For the workspace-local Flutter SDK, replace `flutter` with `.\.flutter-sdk\bin\flutter.bat`.

### Checks

```powershell
flutter analyze
flutter test
```
