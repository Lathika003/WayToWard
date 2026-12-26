# WayToWard map author

Open **index.html** directly in desktop Chrome or Edge. From the repository root in Windows PowerShell:

```powershell
Start-Process .\tools\map-author\index.html
```

No server, installation or network connection is needed. The editor reads local files and downloads JSON. Nothing is written to the Flutter project automatically.

## Edit an existing map

1. Click **Open SVG** and choose `assets/demo-large.svg`.
2. Click **Import JSON** and choose `assets/demo-large_graph.json`. Expect 20 nodes, 21 undirected edges and seven destinations.
3. Use **Select & move** to drag nodes. Click a marker or use **Select node by ID** to edit its ID or exact coordinates. Click **Save node** to apply form edits. Dragging applies immediately.
4. Click a line to change its endpoints or delete it. Deleting a node also removes its edges and destination entry.
5. Check the validation panel and visually trace each segment through corridors and open doors. The editor cannot detect walls. Add intermediate nodes at turns.
6. Click **Export JSON** to download `demo-large_graph.json`. Compare it with the original before replacing a project asset. Unsaved work lives in the current tab only.

## Create a graph

- Name the SVG after the map ID, e.g. `demo-large.svg`. Use letters, numbers, underscores or hyphens. Include a positive-width, positive-height `viewBox`. The editor uses the filename stem and all four viewBox values. Mismatched imports are rejected.
- Choose **Add node**, click a point, enter a unique ID and click **Add node** in the form. The first ID defaults to `entrance`. Pointer positions are rounded to 0.01 SVG units. Numeric fields allow finer edits.
- Choose **Connect** and click two markers. Repeat for each segment. Click an empty area to clear the first endpoint.
- To make a node selectable in the app, check **Destination**, enter a display name and save.
- Flutter starts at the node named `entrance`. **Set as start** renames the selected node or swaps IDs with the current entrance after confirmation. Edges and destinations stay at the same physical locations. Update printed QR codes affected by ID changes.
- Export requires an entrance, at least one destination, valid coordinates and edges, and a path from the entrance to every destination. Unreachable non-destination nodes produce a warning. Disconnected destinations and bounds errors can be repaired in the editor. Fix malformed JSON, duplicate keys or invalid references in the source before importing.

The file contains `mapId`, `viewBox`, `destinations` (node ID → name), `nodes` (node ID → [x, y]) and `edges` (pairs of node IDs). Existing extra metadata such as Small Demo's `units` is retained. Map labels, asset registration and Flutter's map selector are outside this tool.

## Optional developer tests

Run from the repository root using Node 24 and a local Chromium browser. Neither is a package dependency. The browser test uses a temporary copy of the editor, embedded Large Demo fixtures, synthetic pointer clicks and a separate temporary browser profile. It inspects the export blob without saving a download.

```powershell
node --test tools/map-author/graph.test.js
node tools/map-author/browser-test.cjs "C:\Program Files\Google\Chrome\Application\chrome.exe"
```
