import Foundation
import RoomPlan
import simd

// MARK: - Dimension summary (Codable -> JSON export)

struct ElementSummary: Codable, Identifiable {
    var id = UUID()
    let kind: String          // wall / door / window / opening / object category
    let widthM: Float
    let heightM: Float
    let depthM: Float
    let center: [Float]       // x, y, z in meters, scan space
    /// Orientation axes (unit vectors, scan space) for Mac converters
    /// (json-to-skp.py). Optional so old JSON still decodes.
    var axisX: [Float]? = nil
    var axisY: [Float]? = nil
    var axisZ: [Float]? = nil
    let confidence: String

    var widthFtIn: String { Floorplan.feetInches(widthM) }
    var heightFtIn: String { Floorplan.feetInches(heightM) }
}

struct RoomSummary: Codable {
    let generatedISO8601: String
    let units: String
    /// Bounding-box extents of the wall endpoints (estimate for non-rectangular rooms).
    let overallWidthM: Float
    let overallDepthM: Float
    let ceilingHeightM: Float
    let floorAreaSqMEstimate: Float
    let walls: [ElementSummary]
    let doors: [ElementSummary]
    let windows: [ElementSummary]
    let openings: [ElementSummary]
    let objects: [ElementSummary]

    var floorAreaSqFtEstimate: Float { floorAreaSqMEstimate * 10.7639 }
}

/// A 2D wall segment in plan (x/z) space, meters.
struct PlanSegment: Identifiable {
    let id = UUID()
    let kind: String
    let start: SIMD2<Float>
    let end: SIMD2<Float>
    let lengthM: Float
}

enum Floorplan {

    // MARK: Formatting

    static func feetInches(_ meters: Float) -> String {
        let totalInches = meters * 39.3701
        var feet = Int(totalInches / 12)
        var inches = Int((totalInches - Float(feet) * 12).rounded())
        if inches == 12 { feet += 1; inches = 0 }
        return "\(feet)'-\(inches)\""
    }

    // MARK: Geometry helpers

    /// Endpoints of a surface's centerline in plan space.
    static func segment(for surface: CapturedRoom.Surface, kind: String) -> PlanSegment {
        let center = SIMD3<Float>(surface.transform.columns.3.x,
                                  surface.transform.columns.3.y,
                                  surface.transform.columns.3.z)
        var axis = SIMD3<Float>(surface.transform.columns.0.x,
                                surface.transform.columns.0.y,
                                surface.transform.columns.0.z)
        let len = simd_length(axis)
        if len > 0 { axis /= len }
        let half = axis * (surface.dimensions.x / 2)
        let a = center - half
        let b = center + half
        return PlanSegment(kind: kind,
                           start: SIMD2<Float>(a.x, a.z),
                           end: SIMD2<Float>(b.x, b.z),
                           lengthM: surface.dimensions.x)
    }

    static func segments(for room: CapturedRoom) -> [PlanSegment] {
        room.walls.map { segment(for: $0, kind: "wall") }
            + room.doors.map { segment(for: $0, kind: "door") }
            + room.windows.map { segment(for: $0, kind: "window") }
            + room.openings.map { segment(for: $0, kind: "opening") }
    }

    private static func summarize(_ surface: CapturedRoom.Surface, kind: String, scale: Float) -> ElementSummary {
        ElementSummary(kind: kind,
                       widthM: surface.dimensions.x * scale,
                       heightM: surface.dimensions.y * scale,
                       depthM: surface.dimensions.z * scale,
                       center: [surface.transform.columns.3.x * scale,
                                surface.transform.columns.3.y * scale,
                                surface.transform.columns.3.z * scale],
                       axisX: [surface.transform.columns.0.x, surface.transform.columns.0.y, surface.transform.columns.0.z],
                       axisY: [surface.transform.columns.1.x, surface.transform.columns.1.y, surface.transform.columns.1.z],
                       axisZ: [surface.transform.columns.2.x, surface.transform.columns.2.y, surface.transform.columns.2.z],
                       confidence: "\(surface.confidence)")
    }

    static func summary(for room: CapturedRoom, scale: Float = 1) -> RoomSummary {
        let wallSegments = room.walls.map { segment(for: $0, kind: "wall") }
        var minX: Float = .greatestFiniteMagnitude, maxX: Float = -.greatestFiniteMagnitude
        var minZ: Float = .greatestFiniteMagnitude, maxZ: Float = -.greatestFiniteMagnitude
        for seg in wallSegments {
            for p in [seg.start, seg.end] {
                minX = min(minX, p.x); maxX = max(maxX, p.x)
                minZ = min(minZ, p.y); maxZ = max(maxZ, p.y)
            }
        }
        let width = (wallSegments.isEmpty ? 0 : maxX - minX) * scale
        let depth = (wallSegments.isEmpty ? 0 : maxZ - minZ) * scale
        let ceiling = (room.walls.map(\.dimensions.y).max() ?? 0) * scale

        return RoomSummary(
            generatedISO8601: ISO8601DateFormatter().string(from: Date()),
            units: "meters (width/height/depth per element; overall = wall bounding box)",
            overallWidthM: width,
            overallDepthM: depth,
            ceilingHeightM: ceiling,
            floorAreaSqMEstimate: width * depth,
            walls: room.walls.map { summarize($0, kind: "wall", scale: scale) },
            doors: room.doors.map { summarize($0, kind: "door", scale: scale) },
            windows: room.windows.map { summarize($0, kind: "window", scale: scale) },
            openings: room.openings.map { summarize($0, kind: "opening", scale: scale) },
            objects: room.objects.map {
                ElementSummary(kind: "\($0.category)",
                               widthM: $0.dimensions.x * scale,
                               heightM: $0.dimensions.y * scale,
                               depthM: $0.dimensions.z * scale,
                               center: [$0.transform.columns.3.x * scale,
                                        $0.transform.columns.3.y * scale,
                                        $0.transform.columns.3.z * scale],
                               axisX: [$0.transform.columns.0.x, $0.transform.columns.0.y, $0.transform.columns.0.z],
                               axisY: [$0.transform.columns.1.x, $0.transform.columns.1.y, $0.transform.columns.1.z],
                               axisZ: [$0.transform.columns.2.x, $0.transform.columns.2.y, $0.transform.columns.2.z],
                               confidence: "\($0.confidence)")
            })
    }

    // MARK: Exports

    static func jsonData(for room: CapturedRoom, scale: Float = 1) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(summary(for: room, scale: scale))
    }

    /// Dimensioned 2D floorplan as SVG (walls black, doors green,
    /// windows blue, openings orange; wall lengths labeled ft-in).
    static func svg(for room: CapturedRoom, scale: Float = 1) -> String {
        let segs = segments(for: room)
        guard !segs.isEmpty else {
            return "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"400\" height=\"100\"><text x=\"10\" y=\"50\">No walls captured</text></svg>"
        }
        var minX: Float = .greatestFiniteMagnitude, maxX: Float = -.greatestFiniteMagnitude
        var minZ: Float = .greatestFiniteMagnitude, maxZ: Float = -.greatestFiniteMagnitude
        for seg in segs {
            for p in [seg.start, seg.end] {
                minX = min(minX, p.x); maxX = max(maxX, p.x)
                minZ = min(minZ, p.y); maxZ = max(maxZ, p.y)
            }
        }
        let pxPerMeter: Float = 80
        let pad: Float = 60
        let w = (maxX - minX) * pxPerMeter + pad * 2
        let h = (maxZ - minZ) * pxPerMeter + pad * 2
        func px(_ p: SIMD2<Float>) -> (Float, Float) {
            ((p.x - minX) * pxPerMeter + pad, (p.y - minZ) * pxPerMeter + pad)
        }
        let colors = ["wall": "#111111", "door": "#1a9e4b",
                      "window": "#1a6fd4", "opening": "#e07b00"]
        var out = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(Int(w))\" height=\"\(Int(h))\" viewBox=\"0 0 \(Int(w)) \(Int(h))\">\n"
        out += "<rect width=\"100%\" height=\"100%\" fill=\"white\"/>\n"
        let sum = summary(for: room, scale: scale)
        out += "<text x=\"\(pad)\" y=\"30\" font-family=\"sans-serif\" font-size=\"16\">Floorplan — \(feetInches(sum.overallWidthM)) x \(feetInches(sum.overallDepthM)), ceiling \(feetInches(sum.ceilingHeightM)), ~\(Int(sum.floorAreaSqFtEstimate.rounded())) sq ft (bbox estimate)</text>\n"
        for seg in segs {
            let (x1, y1) = px(seg.start)
            let (x2, y2) = px(seg.end)
            let color = colors[seg.kind] ?? "#888888"
            let width = seg.kind == "wall" ? 5 : 3
            out += "<line x1=\"\(x1)\" y1=\"\(y1)\" x2=\"\(x2)\" y2=\"\(y2)\" stroke=\"\(color)\" stroke-width=\"\(width)\" stroke-linecap=\"round\"/>\n"
            if seg.kind == "wall" {
                let mx = (x1 + x2) / 2, my = (y1 + y2) / 2
                out += "<text x=\"\(mx)\" y=\"\(my - 6)\" font-family=\"sans-serif\" font-size=\"12\" text-anchor=\"middle\" fill=\"#333\">\(feetInches(seg.lengthM * scale))</text>\n"
            }
        }
        out += "</svg>\n"
        return out
    }
}
