import SwiftUI
import RoomPlan

struct ContentView: View {
    @StateObject private var manager = ScanManager()
    @State private var showSummary = false
    @State private var shareItems: [Any] = []
    @State private var showShare = false
    @State private var exportError: String?
    @State private var usdOption: ExportOption = .parametric
    /// Systematic scale correction from a tape/laser-measured reference wall.
    @AppStorage("calibrationFactor") private var calibrationFactor: Double = 1.0
    @State private var knownWallInches: String = ""
    /// Running average of overall dims across repeat scans of the same room.
    @AppStorage("avgCount") private var avgCount: Int = 0
    @AppStorage("avgWidthM") private var avgWidthM: Double = 0
    @AppStorage("avgDepthM") private var avgDepthM: Double = 0

    enum ExportOption: String, CaseIterable, Identifiable {
        case parametric = "Parametric (editable boxes)"
        case mesh = "Mesh (polygons)"
        var id: String { rawValue }
        var roomPlanOption: CapturedRoom.USDExportOptions {
            self == .parametric ? .parametric : .mesh
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if !ScanManager.isSupported {
                    unsupportedView
                } else {
                    switch manager.state {
                    case .idle, .failed:
                        startView
                    case .scanning, .processing, .done:
                        scanningView
                    }
                }
            }
            .navigationTitle("LiDAR Room Scan")
            .sheet(isPresented: $showSummary) { summarySheet }
            .sheet(isPresented: $showShare) { ShareSheet(items: shareItems) }
            .alert("Export failed", isPresented: Binding(
                get: { exportError != nil },
                set: { if !$0 { exportError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(exportError ?? "") }
            .onChange(of: manager.state) { _, newState in
                if newState == .done { showSummary = true }
            }
        }
    }

    // MARK: - States

    private var unsupportedView: some View {
        ContentUnavailableView(
            "LiDAR Required",
            systemImage: "cube.transparent",
            description: Text("RoomPlan needs an iPhone or iPad Pro with a LiDAR Scanner. This device does not report LiDAR support."))
    }

    private var startView: some View {
        VStack(spacing: 24) {
            Image(systemName: "viewfinder.rectangular")
                .font(.system(size: 64))
                .foregroundStyle(.tint)
            Text("Scan a room with LiDAR.\nGet a 3D model (USDZ), a dimensioned\nfloorplan (SVG), and measurements (JSON).")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            if case .failed(let message) = manager.state {
                Text(message).foregroundStyle(.red).font(.footnote)
            }
            Button {
                manager.startScan()
            } label: {
                Label("Start Scan", systemImage: "camera.viewfinder")
                    .font(.headline)
                    .padding(.horizontal, 24).padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            Text("Walk slowly around the room, pointing at walls,\ndoors, windows, and furniture. Tap Done when finished.")
                .font(.footnote).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
    }

    private var scanningView: some View {
        ZStack(alignment: .bottom) {
            RoomCaptureRepresentable(manager: manager)
                .ignoresSafeArea(edges: .bottom)
            HStack(spacing: 16) {
                if manager.state == .scanning {
                    Button(role: .destructive) { manager.reset() } label: {
                        Label("Cancel", systemImage: "xmark")
                    }
                    .buttonStyle(.bordered)
                    Button { manager.finishScan() } label: {
                        Label("Done", systemImage: "checkmark")
                            .font(.headline)
                    }
                    .buttonStyle(.borderedProminent)
                } else if manager.state == .processing {
                    ProgressView("Processing scan…")
                        .padding().background(.thinMaterial, in: Capsule())
                } else if manager.state == .done {
                    Button { manager.reset() } label: {
                        Label("New Scan", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(.bordered)
                    Button { showSummary = true } label: {
                        Label("Dimensions & Export", systemImage: "square.and.arrow.up")
                            .font(.headline)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(.bottom, 24)
        }
    }

    // MARK: - Summary + export

    @ViewBuilder
    private var summarySheet: some View {
        if let room = manager.room {
            let sum = Floorplan.summary(for: room, scale: Float(calibrationFactor))
            NavigationStack {
                List {
                    Section("Room") {
                        LabeledContent("Overall",
                                       value: "\(Floorplan.feetInches(sum.overallWidthM)) x \(Floorplan.feetInches(sum.overallDepthM))")
                        LabeledContent("Ceiling", value: Floorplan.feetInches(sum.ceilingHeightM))
                        LabeledContent("Floor area (est.)",
                                       value: "~\(Int(sum.floorAreaSqFtEstimate.rounded())) sq ft")
                    }
                    Section("Floorplan") {
                        FloorplanCanvas(room: room)
                            .frame(height: 260)
                    }
                    elementSection("Walls", sum.walls)
                    elementSection("Doors", sum.doors)
                    elementSection("Windows", sum.windows)
                    elementSection("Openings", sum.openings)
                    elementSection("Objects", sum.objects)
                    Section("Calibration (tape / laser reference)") {
                        let longestScannedM = (sum.walls.map(\.widthM).max() ?? 0)
                            / Float(calibrationFactor)
                        LabeledContent("Longest wall scanned",
                                       value: Floorplan.feetInches(longestScannedM))
                        LabeledContent("Scale factor",
                                       value: String(format: "%.3f", calibrationFactor))
                        HStack {
                            TextField("True length, inches", text: $knownWallInches)
                                .keyboardType(.decimalPad)
                            Button("Apply") {
                                if let known = Double(knownWallInches), known > 0,
                                   longestScannedM > 0 {
                                    calibrationFactor =
                                        known / (Double(longestScannedM) * 39.3701)
                                }
                            }
                        }
                        Button("Reset calibration", role: .destructive) {
                            calibrationFactor = 1.0
                        }
                        Text("Fixes systematic scale error only. LiDAR/RoomPlan is typically ±1-2 cm (about 3/8-3/4 in) per dimension - it cannot guarantee 1/16 in. Field-verify critical dimensions.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Section("Repeat-scan averaging") {
                        if avgCount > 0 {
                            LabeledContent("Average of \(avgCount) scan(s)",
                                           value: "\(Floorplan.feetInches(Float(avgWidthM))) x \(Floorplan.feetInches(Float(avgDepthM)))")
                        }
                        Button("Add this scan to average") {
                            let n = Double(avgCount)
                            avgWidthM = (avgWidthM * n + Double(sum.overallWidthM)) / (n + 1)
                            avgDepthM = (avgDepthM * n + Double(sum.overallDepthM)) / (n + 1)
                            avgCount += 1
                        }
                        if avgCount > 0 {
                            Button("Clear average", role: .destructive) {
                                avgCount = 0; avgWidthM = 0; avgDepthM = 0
                            }
                        }
                        Text("Averaging repeat scans reduces random error; it does not remove systematic bias - calibrate first.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Section("Export") {
                        Picker("USDZ type", selection: $usdOption) {
                            ForEach(ExportOption.allCases) { Text($0.rawValue).tag($0) }
                        }
                        Button {
                            exportAll(room: room)
                        } label: {
                            Label("Export USDZ + DXF + Floorplan + JSON",
                                  systemImage: "square.and.arrow.up")
                        }
                    }
                }
                .navigationTitle("Scan Results")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Close") { showSummary = false }
                    }
                }
            }
        }
    }

    private func elementSection(_ title: String, _ elements: [ElementSummary]) -> some View {
        Section("\(title) (\(elements.count))") {
            if elements.isEmpty {
                Text("None detected").foregroundStyle(.secondary)
            }
            ForEach(elements) { el in
                LabeledContent(el.kind.capitalized,
                               value: "\(el.widthFtIn) x \(el.heightFtIn)")
            }
        }
    }

    /// Writes Room.usdz + floorplan.dxf/.svg + dimensions.json into
    /// Documents/Scans/<timestamp>/ and opens the share sheet.
    private func exportAll(room: CapturedRoom) {
        do {
            let stamp = ISO8601DateFormatter().string(from: Date())
                .replacingOccurrences(of: ":", with: "-")
            let docs = FileManager.default.urls(for: .documentDirectory,
                                                in: .userDomainMask)[0]
            let folder = docs.appendingPathComponent("Scans/\(stamp)",
                                                     isDirectory: true)
            try FileManager.default.createDirectory(at: folder,
                                                    withIntermediateDirectories: true)
            let usdz = folder.appendingPathComponent("Room.usdz")
            try room.export(to: usdz, exportOptions: usdOption.roomPlanOption)

            let scale = Float(calibrationFactor)
            let svg = folder.appendingPathComponent("floorplan.svg")
            try Floorplan.svg(for: room, scale: scale).write(to: svg, atomically: true,
                                               encoding: .utf8)
            let json = folder.appendingPathComponent("dimensions.json")
            try Floorplan.jsonData(for: room, scale: scale).write(to: json)
            let dxf = folder.appendingPathComponent("floorplan.dxf")
            try CADExporter.dxf(for: room, scale: scale).write(to: dxf, atomically: true,
                                               encoding: .utf8)

            shareItems = [usdz, dxf, svg, json]
            showSummary = false
            // Let the summary sheet dismiss before presenting share.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                showShare = true
            }
        } catch {
            exportError = error.localizedDescription
        }
    }
}

/// Simple 2D plan drawing of the captured wall/door/window segments.
struct FloorplanCanvas: View {
    let room: CapturedRoom

    var body: some View {
        Canvas { context, size in
            let segs = Floorplan.segments(for: room)
            guard !segs.isEmpty else { return }
            var minX: Float = .greatestFiniteMagnitude, maxX: Float = -.greatestFiniteMagnitude
            var minZ: Float = .greatestFiniteMagnitude, maxZ: Float = -.greatestFiniteMagnitude
            for seg in segs {
                for p in [seg.start, seg.end] {
                    minX = min(minX, p.x); maxX = max(maxX, p.x)
                    minZ = min(minZ, p.y); maxZ = max(maxZ, p.y)
                }
            }
            let spanX = max(maxX - minX, 0.1), spanZ = max(maxZ - minZ, 0.1)
            let scale = min(Float(size.width) / spanX, Float(size.height) / spanZ) * 0.9
            func point(_ p: SIMD2<Float>) -> CGPoint {
                CGPoint(x: CGFloat((p.x - minX) * scale) + size.width * 0.05,
                        y: CGFloat((p.y - minZ) * scale) + size.height * 0.05)
            }
            for seg in segs {
                var path = Path()
                path.move(to: point(seg.start))
                path.addLine(to: point(seg.end))
                let color: Color = switch seg.kind {
                case "wall": .primary
                case "door": .green
                case "window": .blue
                default: .orange
                }
                context.stroke(path, with: .color(color),
                               lineWidth: seg.kind == "wall" ? 4 : 2.5)
            }
        }
    }
}
