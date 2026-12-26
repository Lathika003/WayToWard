# WayToWard
An offline-first indoor navigation app in development with Flutter, designed to guide hospital visitors from the entrance to the right ward

## Offline demo maps

Both floor plans are fictional. Choose a map and a destination to draw a route from the entrance. Drag to pan, pinch to zoom, and tap **Reset view** to recenter. Switching maps resets the start to the entrance, clears the destination and restores the default view.

| Map | Map ID | Destinations | Routing graph |
| --- | --- | --- | --- |
| Small Demo | `demo` | Lecture Rooms 1 and 2 | `assets/demo_graph.json` |
| Large Demo | `demo-large` | Wards 1–6 and Reception | `assets/demo-large_graph.json` |

Each map uses a local SVG floor plan and a JSON label file named after its map ID. Labels and graph nodes use SVG viewBox coordinates with no physical units.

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

Encode `waytoward:v1:<map_id>:<node_id>` as plain text in a QR code. Use the exact case and omit spaces and line breaks. The scanner accepts only nodes in the active map's graph, even when both maps share a node ID such as `entrance`.

| Map | Checkpoint | Payload |
| --- | --- | --- |
| Small Demo | Entrance | `waytoward:v1:demo:entrance` |
| Small Demo | West turn | `waytoward:v1:demo:west_turn` |
| Small Demo | East turn | `waytoward:v1:demo:east_turn` |
| Large Demo | Entrance | `waytoward:v1:demo-large:entrance` |
| Large Demo | Reception | `waytoward:v1:demo-large:reception` |
| Large Demo | Ward 1 door | `waytoward:v1:demo-large:ward_1_door` |
| Large Demo | Ward 6 door | `waytoward:v1:demo-large:ward_6_door` |

The Android build bundles the ML Kit scanner. To check first use offline, install the app, enable airplane mode with Wi-Fi off, and select Lecture Room 1. Tap **Scan QR**, allow camera access and scan the east turn code from another screen or printout. **Last scanned location** should show **East turn** and the route should start on the right side of the corridor.

Scan the west turn code to check that the route changes. Try a URL or an unknown node and tap **Cancel** to verify the previous start is preserved. **Reset view** only recenters the map. **Reset to Entrance** restores the default starting point and keeps the destination.

Switch to **Large Demo**, select **Ward 6**, then scan the Ward 1 door code. The route should cross the central corridor. Scanning the Small Demo entrance code should leave the start at Ward 1.
