# WayToWard
An offline-first indoor navigation app in development with Flutter, designed to guide hospital visitors from the entrance to the right ward

## Offline demo maps

All floor plans are fictional. Choose a map and a destination to draw a route from the entrance. Scroll the map selector horizontally if necessary. Drag to pan, pinch to zoom, and tap **Reset view** to recenter. Switching maps resets the start to the entrance, clears the destination and restores the default view.

| Map | Map ID | Destinations | Routing graph |
| --- | --- | --- | --- |
| Small Demo | `demo` | Lecture Rooms 1 and 2 | `assets/demo_graph.json` |
| Large Demo | `demo-large` | Wards 1–6 and Reception | `assets/demo-large_graph.json` |
| Clinic Demo | `demo-clinic` | Lab and Pharmacy | `assets/demo-clinic_graph.json` |

The app reads [assets/maps.json](assets/maps.json) in display order and opens the first map. Each entry points to a bundled SVG, a label file and a routing graph. Labels and graph nodes use SVG viewBox coordinates with no physical units.

## Add another bundled map

1. Pick a unique, permanent ID, for example `demo-annex`. Use letters, digits, hyphens or underscores. Save a trusted, self-contained SVG as `demo-annex.svg`. Set a numeric `viewBox`, for example `0 0 480 480`. Omit explicit width and height or match the viewBox dimensions. Use local SVG fragments only and keep room names in the labels file.
2. Open [Map Author](tools/map-author/index.html) locally and load the SVG. The filename stem becomes the graph map ID. Set the start to `entrance`, connect the nodes, and mark at least one named destination. Check every segment against the walls and doors. Follow the [editor instructions](tools/map-author/README.md) to export the graph and the labels separately. Export an empty labels array if the map needs no labels.
3. Copy `demo-annex.svg`, `demo-annex.json` and `demo-annex_graph.json` directly into `assets/`. Flutter includes files at this directory level automatically. Keep the directory limited to trusted app assets. Use distinct files per map, with no nested directories, URLs or absolute paths.
4. Append the following object to the `maps` array in `assets/maps.json`, adding a comma after the previous entry. Keep `version` at `1`. The ID must match the graph's `mapId`. The graph's four `viewBox` numbers must match the SVG and all label centers and nodes must lie within it.

```json
{
  "id": "demo-annex",
  "name": "Annex Demo",
  "svg": "assets/demo-annex.svg",
  "labels": "assets/demo-annex.json",
  "graph": "assets/demo-annex_graph.json"
}
```

5. Stop any running app and run the following from the repository root in PowerShell. The registry test checks each bundled map and every destination. A full rebuild includes the new assets. No Dart edits, package changes or runtime file imports are needed.

```powershell
.\.flutter-sdk\bin\flutter.bat analyze
.\.flutter-sdk\bin\flutter.bat test
.\.flutter-sdk\bin\flutter.bat devices
.\.flutter-sdk\bin\flutter.bat run -d <android-device-id>
```

Replace `<android-device-id>` with the ID shown by `devices`. Select the new map, verify each route visually and scan a matching checkpoint from Map Author. Existing QR cards depend on stable map and node IDs. An invalid registry shows a map-list error. A bad SVG or label file shows a map error, while a bad graph leaves the map visible with routing and scanning disabled.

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
| Clinic Demo | Entrance | `waytoward:v1:demo-clinic:entrance` |
| Clinic Demo | Junction | `waytoward:v1:demo-clinic:junction` |
| Clinic Demo | Lab door | `waytoward:v1:demo-clinic:lab_door` |
| Clinic Demo | Pharmacy door | `waytoward:v1:demo-clinic:pharmacy_door` |

The Android build bundles the ML Kit scanner. To check first use offline, install the app, enable airplane mode with Wi-Fi off, and select Lecture Room 1. Tap **Scan QR**, allow camera access and scan the east turn code from another screen or printout. **Last scanned location** should show **East turn** and the route should start on the right side of the corridor.

Scan the west turn code to check that the route changes. Try a URL or an unknown node and tap **Cancel** to verify the previous start is preserved. **Reset view** only recenters the map. **Reset to Entrance** restores the default starting point and keeps the destination.

Switch to **Large Demo**, select **Ward 6**, then scan the Ward 1 door code. The route should cross the central corridor. Scanning the Small Demo entrance code should leave the start at Ward 1.

For **Clinic Demo**, load `demo-clinic.svg` and `demo-clinic_graph.json` in Map Author. Choose **QR cards** and select the Lab door and Junction. In the Android app, choose **Clinic Demo** and **Pharmacy**. The route should go up from Entrance, turn right and end at the Pharmacy door. Scan the Lab door code and check that the route now crosses the corridor from left to right. Scan the Small Demo entrance code and cancel the invalid scan. The start should remain at the Lab door. Scan Junction, then try pan, pinch, **Reset view**, **Reset to Entrance** and switching maps.
