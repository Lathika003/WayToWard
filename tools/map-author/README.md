# WayToWard map author

Open **index.html** directly in desktop Chrome or Edge. From the repository root in Windows PowerShell:

```powershell
Start-Process .\tools\map-author\index.html
```

No server, installation or network connection is needed. The editor reads local files and downloads JSON. Nothing is written to the Flutter project automatically.

## Edit an existing map

1. Click **Open SVG** and choose `assets/demo-large.svg`.
2. Click **Import graph** and choose `assets/demo-large_graph.json`. Expect 20 nodes, 21 undirected edges and seven destinations.
3. Use **Select & move** to drag nodes. Click a marker or use **Select node by ID** to edit its ID or exact coordinates. Click **Save node** to apply form edits. Dragging applies immediately.
4. Click a line to change its endpoints or delete it. Deleting a node also removes its edges and destination entry.
5. Check the validation panel and visually trace each segment through corridors and open doors. The editor cannot detect walls. Add intermediate nodes at turns.
6. Click **Export graph** to download `demo-large_graph.json`. Compare it with the original before replacing a project asset. Unsaved work lives in the current tab only.

## Create a graph

- Name the SVG after the map ID, e.g. `demo-large.svg`. Use letters, numbers, underscores or hyphens. Include a positive-width, positive-height `viewBox`. The editor uses the filename stem and all four viewBox values. Mismatched imports are rejected.
- Choose **Add node**, click a point, enter a unique ID and click **Add node** in the form. The first ID defaults to `entrance`. Pointer positions are rounded to 0.01 SVG units. Numeric fields allow finer edits.
- Choose **Connect** and click two markers. Repeat for each segment. Click an empty area to clear the first endpoint.
- To make a node selectable in the app, check **Destination**, enter a display name and save.
- Flutter starts at the node named `entrance`. **Set as start** renames the selected node or swaps IDs with the current entrance after confirmation. Edges and destinations stay at the same physical locations. Update printed QR codes affected by ID changes.
- Export requires an entrance, at least one destination, valid coordinates and edges, and a path from the entrance to every destination. Unreachable non-destination nodes produce a warning. Disconnected destinations and bounds errors can be repaired in the editor. Fix malformed JSON, duplicate keys or invalid references in the source before importing.

The file contains `mapId`, `viewBox`, `destinations` (node ID → name), `nodes` (node ID → [x, y]) and `edges` (pairs of node IDs). Existing extra metadata such as Small Demo's `units` is retained. Asset registration and Flutter's map selector are outside this tool.

## Edit labels

1. Open the SVG and choose **Labels**. Select **Import labels** and open the matching label file, e.g. `assets/demo-large.json`. The labels file has no map ID, so check the preview against the floor plan.
2. Click an empty spot, enter text and choose **Save label**. Drag an existing label to move its center, or select it by name to edit text and coordinates or delete it. Dragging saves the position in the current session.
3. Choose **Export labels** to download `<mapId>.json`. Labels have their own export, independent of the graph. Export both files if you edited both. A label needs nonblank text and finite coordinates inside the SVG viewBox.

The Flutter format is `{"labels":[{"text":"Ward 1","x":90,"y":148}]}`. Coordinates refer to the center in SVG units. The browser font preview can differ slightly from Flutter.

## Print checkpoint cards

Load the matching SVG and graph. Choose **QR cards**, check the desired nodes and review the names and exact payloads. Choose **Print / Save PDF**, then select a printer or **Save as PDF**. Disable browser headers and footers. Print at actual size and keep the white margins intact. Test a printed card in WayToWard with the matching map active before placing it.

For example, Ward 6 encodes `waytoward:v1:demo-large:ward_6_door`. A destination name or room label may change without changing a code. Renaming or deleting a node, changing the start ID or renaming the SVG can invalidate printed codes or redirect them to a different location. Recheck affected cards after any such change.

The editor uses Kazuhiko Arase's [qrcode-generator 2.0.4](https://www.npmjs.com/package/qrcode-generator/v/2.0.4), copied from the package's `dist/qrcode.js` into [vendor/qrcode.js](vendor/qrcode.js). See the [upstream source](https://github.com/kazuhikoarase/qrcode-generator) and bundled [MIT license](vendor/LICENSE). Encoding runs locally in byte mode with error correction M, black modules on white and a five-module quiet zone on each side.

## Optional developer tests

Run from the repository root using Node 24 and a local Chromium browser. Neither is a package dependency. The browser test uses a temporary copy of the editor, embedded Large Demo fixtures, synthetic pointer clicks and a separate temporary browser profile. It inspects the export blob without saving a download.

```powershell
node --test tools/map-author/graph.test.js
node tools/map-author/browser-test.cjs "C:\Program Files\Google\Chrome\Application\chrome.exe"
```

The browser test also checks label placement and dragging, label round trips, cancelled node renames, selected cards, contrast and quiet zones at two viewport sizes. Append `--decode` to the browser command to verify the rendered PNGs with a local Python installation containing OpenCV and NumPy. These are optional test tools only.

Append `--print` to check that Chrome's temporary PDF contains the three selected QR images. Both flags can be used together.

## Milestone 6B files

- `index.html`, `style.css` and `editor.js` handle the label editor, checkpoint selection, rename warnings and print layout.
- `exports.js` validates label records, formats checkpoint names and payloads, and renders the cards with `vendor/qrcode.js` and its accompanying `vendor/LICENSE`.
- `graph.test.js` and `browser-test.cjs` cover data validation and browser workflows. This README covers usage and verification.
