import SwiftUI
import RoomPlan

struct ContentView: View {
    @StateObject private var manager = ScanManager()
    @State private var showSummary = false
    @State private var shareItems: [Any] = []
    @State private var showShare = false
    @State private var showExportPicker = false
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
            .sheet(isPresented: $showExportPicker) {
                if let room = manager.room { formatPicker(room: room) }
            }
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
            Text("Scan a room with LiDAR.\nExport CAD (DXF/IFC), 3D (USDZ/OBJ/STL/DAE/GLB),\nand dimensioned floorplan docs (PDF/PNG/CSV).")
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
                        Button { showExportPicker = true } label: {
                            Label("Export", systemImage: "square.and.arrow.up")
                                .font(.headline)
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

    // MARK: - Format picker (one Export button -> picker -> share sheet)

    struct ExportFormat: Identifiable {
        let id: String
        let title: String
        let note: String
    }

    static let exportFormats: [ExportFormat] = [
        .init(id: "dwg", title: "DWG", note: "AutoCAD drawing, generated in-app"),
        .init(id: "dxf", title: "DXF", note: "CAD plan, inches, layered"),
        .init(id: "ifc", title: "IFC", note: "BIM model (IFC4)"),
        .init(id: "step", title: "STEP", note: "AP214 solids, inches"),
        .init(id: "fbx", title: "FBX", note: "FBX 7.4, inches"),
        .init(id: "obj", title: "OBJ", note: "OBJ + MTL, inches"),
        .init(id: "stl", title: "STL", note: "Mesh, inches"),
        .init(id: "ply", title: "PLY", note: "Mesh + colors, inches"),
        .init(id: "dae", title: "DAE", note: "COLLADA, meters"),
        .init(id: "glb", title: "GLB", note: "Binary glTF, meters"),
        .init(id: "usdz", title: "USDZ", note: "Apple AR model"),
        .init(id: "pdf", title: "PDF", note: "Dimensioned floorplan"),
        .init(id: "png", title: "PNG", note: "Dimensioned floorplan image"),
        .init(id: "svg", title: "SVG", note: "Dimensioned floorplan vector"),
        .init(id: "csv", title: "CSV", note: "Dimensions table, ft-in"),
        .init(id: "json", title: "JSON", note: "Dimensions + orientation"),
        .init(id: "revit", title: "Revit (via IFC)", note: "Link IFC in Revit, Save As .rvt"),
        .init(id: "sketchup", title: "SketchUp (via DAE)", note: "Import DAE in SketchUp"),
        .init(id: "enscape", title: "Enscape (via host)", note: "Import DAE/IFC into SketchUp/Revit, run Enscape there"),
        .init(id: "all", title: "Export All (ZIP)", note: "Every format in one zip"),
    ]

    @ViewBuilder
    private func formatPicker(room: CapturedRoom) -> some View {
        NavigationStack {
            List(Self.exportFormats) { format in
                Button {
                    showExportPicker = false
                    export(room: room, formatID: format.id)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(format.title).foregroundStyle(.primary)
                        Text(format.note).font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Export Format")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showExportPicker = false }
                }
            }
        }
    }

    /// Generates one format (or all, zipped) in-app, writes to
    /// Documents/Scans/<timestamp>/, opens the iOS share sheet.
    private func export(room: CapturedRoom, formatID: String) {
        do {
            let scale = Float(calibrationFactor)
            let files = try generateFiles(room: room, formatID: formatID,
                                          scale: scale)
            let stamp = ISO8601DateFormatter().string(from: Date())
                .replacingOccurrences(of: ":", with: "-")
            let docs = FileManager.default.urls(for: .documentDirectory,
                                                in: .userDomainMask)[0]
            let folder = docs.appendingPathComponent("Scans/\(stamp)",
                                                     isDirectory: true)
            try FileManager.default.createDirectory(at: folder,
                                                    withIntermediateDirectories: true)
            var urls: [URL] = []
            for file in files {
                let url = folder.appendingPathComponent(file.name)
                try file.data.write(to: url)
                urls.append(url)
            }
            shareItems = urls
            showSummary = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                showShare = true
            }
        } catch {
            exportError = error.localizedDescription
        }
    }

    private func generateFiles(room: CapturedRoom, formatID: String,
                               scale: Float) throws -> [(name: String, data: Data)] {
        func text(_ name: String, _ string: String) -> (String, Data) {
            (name, Data(string.utf8))
        }
        func usdz() throws -> (String, Data) {
            let tmp = FileManager.default.temporaryDirectory
                .appendingPathComponent("Room-\(UUID().uuidString).usdz")
            defer { try? FileManager.default.removeItem(at: tmp) }
            try room.export(to: tmp, exportOptions: usdOption.roomPlanOption)
            return ("Room.usdz", try Data(contentsOf: tmp))
        }
        switch formatID {
        case "dwg":
            return [("floorplan.dwg", try DWGConverter.dwgData(for: room, scale: scale))]
        case "dxf":
            return [text("floorplan.dxf", CADExporter.dxf(for: room, scale: scale))]
        case "ifc", "revit":
            return [text("model.ifc", IFCExporter.ifc(for: room, scale: scale))]
        case "step":
            return [text("model.step", StepFbxExporter.step(for: room, scale: scale))]
        case "fbx":
            return [text("model.fbx", StepFbxExporter.fbx(for: room, scale: scale))]
        case "obj":
            return [text("model.obj", Exporters.obj(for: room, scale: scale)),
                    text("model.mtl", Exporters.mtl())]
        case "stl":
            return [text("model.stl", Exporters.stl(for: room, scale: scale))]
        case "ply":
            return [text("model.ply", Exporters.ply(for: room, scale: scale))]
        case "dae", "sketchup", "enscape":
            return [text("model.dae", Exporters.dae(for: room, scale: scale))]
        case "glb":
            return [("model.glb", Exporters.glb(for: room, scale: scale))]
        case "usdz":
            return [try usdz()]
        case "pdf":
            return [("floorplan.pdf", DocsExporter.pdfData(for: room, scale: scale))]
        case "png":
            guard let png = DocsExporter.pngData(for: room, scale: scale) else {
                throw NSError(domain: "Export", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: "PNG render failed"])
            }
            return [("floorplan.png", png)]
        case "svg":
            return [text("floorplan.svg", Floorplan.svg(for: room, scale: scale))]
        case "csv":
            return [text("dimensions.csv", Exporters.csv(for: room, scale: scale))]
        case "json":
            return [("dimensions.json",
                     try Floorplan.jsonData(for: room, scale: scale))]
        case "all":
            var all: [(name: String, data: Data)] = []
            for id in ["dwg", "dxf", "ifc", "step", "fbx", "obj", "stl",
                       "ply", "dae", "glb", "usdz", "pdf", "png", "svg",
                       "csv", "json"] {
                all += try generateFiles(room: room, formatID: id, scale: scale)
            }
            all.append(text("EXPORT-README.txt", Exporters.exportReadme))
            return [("3D-Space-Scanner-Export.zip", ZipWriter.zip(files: all))]
        default:
            return []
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
