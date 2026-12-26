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

## Offline QR checkpoints

Encode each payload as plain text in a separate QR code. Use the exact case and omit spaces and line breaks.

| Checkpoint | Payload |
| --- | --- |
| Entrance | `waytoward:v1:demo:entrance` |
| West turn | `waytoward:v1:demo:west_turn` |
| East turn | `waytoward:v1:demo:east_turn` |

The Android build bundles the ML Kit scanner. To check first use offline, install the app, enable airplane mode with Wi-Fi off, and select Lecture Room 1. Tap **Scan QR**, allow camera access and scan the east turn code from another screen or printout. **Last scanned location** should show **East turn** and the route should start on the right side of the corridor.

Scan the west turn code to check that the route changes. Try a URL or an unknown node and tap **Cancel** to verify the previous start is preserved. **Reset view** only recenters the map. **Reset to Entrance** restores the default starting point and keeps the destination.
