# LiDAR Room Scan (iPhone, SwiftUI + RoomPlan/ARKit)

Scan a room with the iPhone LiDAR, get:
1. **Room.usdz** — 3D model (parametric editable boxes, or mesh)
2. **floorplan.dxf** — CAD floorplan, inches, layered
   (WALL / DOOR / WINDOW / OPENING / DIMENSION / TEXT), wall lengths
   labeled ft-in, overall dimension lines. Convert to DWG on the Mac
   with `dxf-to-dwg.sh` (see below).
3. **floorplan.svg** — dimensioned 2D plan
4. **dimensions.json** — overall size, ceiling, area estimate, every
   wall/door/window/opening/object with width/height/depth + confidence

Exports go to the app's Documents/Scans/<timestamp>/ and open the
iOS share sheet (AirDrop / Files / Mail).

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

iOS has no DWG writer, so the app exports DXF (opens directly in
AutoCAD, Bluebeam, LibreCAD, QCAD, FreeCAD). For a true .dwg:

```
./dxf-to-dwg.sh path/to/floorplan.dxf
```

Checked 2026-12-22: **no converter is installed on the iMac yet**
(no ODA File Converter, LibreDWG, QCAD, LibreCAD, FreeCAD, AutoCAD).
Install one free option when the machine is idle (not during a render):
1. ODA File Converter (recommended): https://www.opendesign.com/guestfiles/oda_file_converter
2. LibreDWG: `brew install libredwg` (Intel Mac may compile — slow)

The script auto-detects either and writes floorplan.dwg beside the DXF.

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
- `dxf-to-dwg.sh` — Mac DXF→DWG conversion
