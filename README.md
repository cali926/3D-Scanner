# LiDAR Room Scan (iPhone, SwiftUI + RoomPlan/ARKit)

Scan a room with the iPhone LiDAR, tap **Export**, pick a format,
share sheet opens. Generated in-app, no Mac step:

| Picker entry | File | Notes |
|---|---|---|
| DWG | floorplan.dwg | R2000, in-app via vendored LibreDWG (GPL-3.0) |
| DXF | floorplan.dxf | 2D plan, inches, layered, ft-in labels |
| IFC | model.ifc | IFC4 BIM solids, meters |
| STEP | model.step | AP214 manifold solids, inches |
| FBX | model.fbx | FBX 7.4 ASCII, inches |
| OBJ | model.obj/.mtl | inches |
| STL / PLY | model.stl/.ply | mesh, inches |
| DAE | model.dae | COLLADA, meters, Z-up |
| GLB | model.glb | binary glTF, meters |
| USDZ | Room.usdz | parametric boxes or mesh |
| PDF/PNG/SVG | floorplan.* | dimensioned plan, ft-in, scale bar |
| CSV/JSON | dimensions.* | ft-in + inches + meters + axes |
| Revit (via IFC) | model.ifc | Link IFC in Revit, Save As .rvt |
| SketchUp (via DAE) | model.dae | Import in SketchUp |
| Enscape (via host) | model.dae | Import into SketchUp/Revit, run Enscape there |
| Export All | ZIP | every format + EXPORT-README.txt |

Native-format honesty:
1. **.rvt**: cannot be written free/on iOS — Autodesk-proprietary,
   only Revit (Windows) writes it. IFC link is the route.
2. **.skp**: Trimble-proprietary, official SDK desktop-only. DAE
   import in-app route; optional Mac `json-to-skp.py` writes a real
   .skp via free OpenSKP (reverse-engineered, verify in SketchUp).
3. **Enscape**: no standalone model file exists — plugin inside
   Revit/SketchUp/Rhino/ArchiCAD/Vectorworks. Host import first.
4. **DWG**: real in-app conversion, LibreDWG vendored in
   `Vendor/LibreDWG/` (GPL-3.0, COPYING included, personal sideload).

Exports also saved to Documents/Scans/<timestamp>/.

## Accuracy — read this (1/16" target)

1. The DXF is drawn at full CAD precision (coordinates to 0.0001"),
   but **the scan itself is not 1/16" accurate and cannot be made so.**
   1/16" = 1.6 mm. iPhone LiDAR + RoomPlan dimensions are typically
   **±1–2 cm (about 3/8"–3/4")** per wall, worse with poor light,
   glossy/dark surfaces, clutter, or fast scanning.
2. What helps, built into the app:
   - **Calibration**: tape/laser-measure the longest wall, enter its
     true length in inches in Scan Results → Calibration → Apply.
     This removes systematic scale bias for that room/session.
   - **Repeat-scan averaging**: scan the same room 2–3 times, tap
     "Add this scan to average" each time. Reduces random error.
   - Slow scan, good light, cover every wall fully, keep ~3–10 ft
     from surfaces.
3. Even calibrated + averaged, expect roughly ±1/4"–1/2" on good
   scans. **Field-verify every critical dimension** (cabinets,
   openings, anything fabricated) with tape/laser before building.
   The DXF itself is stamped "FIELD VERIFY ALL DIMENSIONS".

## DWG conversion

Built in: Export -> DWG. Vendored LibreDWG 0.14 (GPL-3.0) converts
the generated DXF to R2000 DWG on-device. `dxf-to-dwg.sh` remains
as a Mac fallback (ODA File Converter / LibreDWG).

## Xcode status on the iMac (checked 2026-12-22)

1. **Xcode is NOT installed** — only Command Line Tools
   (`xcodebuild` errors: requires Xcode). macOS 15.8.3, load ~8
   (video render running), so nothing heavy was installed/compiled.
2. Install Xcode from the Mac App Store (free, ~15 GB download,
   needs Apple ID sign-in — Martin's step) **after the render
   finishes**, or on any Mac. Then:
   ```
   sudo xcode-select -s /Applications/Xcode.app
   sudo xcodebuild -license accept
   ```
3. This project is staged in the workspace and copied to the iMac at
   `~/local-apps/lidar-room-scan/` — open `LidarRoomScan.xcodeproj`.

## Signing / installing on Martin's iPhone (free, no paid account)

1. Open the project in Xcode, select the LidarRoomScan target →
   Signing & Capabilities.
2. Check "Automatically manage signing", Team = Martin's personal
   Apple ID team (Xcode → Settings → Accounts → add Apple ID first
   if empty). A free personal team works; no $99 developer account
   needed for his own phone.
3. If the bundle ID `com.martinpham.lidarroomscan` collides, change
   it to something unique (e.g. add a number).
4. Plug iPhone in by USB (or same Wi-Fi after first USB pairing),
   select it as the run destination, press Run (▶).
5. First launch: iPhone Settings → General → VPN & Device
   Management → trust the developer certificate.
6. Free-team limits: app expires after **7 days** (re-run from Xcode
   to refresh), max 3 sideloaded apps. Paid Apple Developer ($99/yr)
   removes the 7-day expiry — only worth it if he uses it weekly.

## Requirements / limits

1. iPhone/iPad **Pro with LiDAR**, iOS 17+ (RoomPlan itself is
   iOS 16+; this project targets 17). Non-LiDAR phones show
   "LiDAR Required" — RoomPlan cannot run without the sensor.
2. Single room per scan (RoomPlan merges multi-room via
   StructureBuilder on iOS 17 — not wired up in v1; scan rooms
   separately).
3. Floor area is a bounding-box estimate — wrong for L-shaped rooms.
   Wall lengths are the reliable numbers.
4. Objects (sofa, table, cabinets…) are detected boxes, not exact
   furniture models.
5. Not yet compiled: no Xcode on the iMac and the render owns the
   CPU. First Xcode build may surface small Swift errors to fix —
   the RoomPlan API calls follow Apple's sample patterns
   (RoomCaptureView + delegate, CapturedRoom.export(to:exportOptions:)).

## Files

- `LidarRoomScan/LidarRoomScanApp.swift` — app entry
- `LidarRoomScan/ContentView.swift` — UI, results, calibration,
  averaging, export + share
- `LidarRoomScan/ScanManager.swift` — RoomCaptureView owner/delegate
- `LidarRoomScan/RoomCaptureRepresentable.swift` — SwiftUI bridge
- `LidarRoomScan/Floorplan.swift` — dimensions, JSON, SVG
- `LidarRoomScan/CADExporter.swift` — DXF writer
- `LidarRoomScan/Exporters.swift` — OBJ/STL/PLY/DAE/GLB/CSV + routes
- `LidarRoomScan/IFCExporter.swift` — IFC4 STEP writer
- `LidarRoomScan/StepFbxExporter.swift` — STEP AP214 + FBX 7.4
- `LidarRoomScan/DocsExporter.swift` — PDF/PNG floorplan
- `LidarRoomScan/DWGConverter.swift` + `DWGBridge.c/.h` — LibreDWG bridge
- `LidarRoomScan/ZipWriter.swift` — Export All zip
- `Vendor/LibreDWG/` — vendored LibreDWG 0.14 (GPL-3.0)
- `json-to-skp.py` — optional Mac .skp writer (OpenSKP)
- `dxf-to-dwg.sh` — Mac DXF→DWG conversion
