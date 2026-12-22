import Foundation
import RoomPlan

/// ASCII DXF export (R2000 / AC1015), units = inches, layered:
/// WALL, DOOR, WINDOW, OPENING, DIMENSION, TEXT.
/// Convert to DWG on the Mac with dxf-to-dwg.sh (ODA File Converter
/// or LibreDWG) — there is no DWG writer on iOS.
enum CADExporter {

    static func dxf(for room: CapturedRoom, scale: Float = 1) -> String {
        let segs = Floorplan.segments(for: room)
        let inchesPerMeter: Float = 39.3701 * scale

        var minX: Float = .greatestFiniteMagnitude
        var minZ: Float = .greatestFiniteMagnitude
        var maxX: Float = -.greatestFiniteMagnitude
        var maxZ: Float = -.greatestFiniteMagnitude
        for seg in segs {
            for p in [seg.start, seg.end] {
                minX = min(minX, p.x); maxX = max(maxX, p.x)
                minZ = min(minZ, p.y); maxZ = max(maxZ, p.y)
            }
        }
        if segs.isEmpty { minX = 0; minZ = 0; maxX = 0; maxZ = 0 }

        // Plan coords -> DXF inches, origin at lower-left, Y up (= -Z).
        func pt(_ p: SIMD2<Float>) -> (Float, Float) {
            ((p.x - minX) * inchesPerMeter, (maxZ - p.y) * inchesPerMeter)
        }
        let overallW = (maxX - minX) * inchesPerMeter
        let overallD = (maxZ - minZ) * inchesPerMeter

        var out = ""
        func pair(_ code: Int, _ value: String) { out += "\(code)\n\(value)\n" }
        func num(_ code: Int, _ value: Float) {
            pair(code, String(format: "%.4f", value))
        }

        // HEADER
        pair(0, "SECTION"); pair(2, "HEADER")
        pair(9, "$ACADVER"); pair(1, "AC1015")
        pair(9, "$INSUNITS"); pair(70, "1")          // 1 = inches
        pair(9, "$MEASUREMENT"); pair(70, "0")       // imperial
        pair(9, "$EXTMIN"); num(10, -24); num(20, -24); num(30, 0)
        pair(9, "$EXTMAX"); num(10, overallW + 24); num(20, overallD + 24); num(30, 0)
        pair(0, "ENDSEC")

        // TABLES / LAYER
        pair(0, "SECTION"); pair(2, "TABLES")
        pair(0, "TABLE"); pair(2, "LAYER"); pair(70, "6")
        let layers: [(String, Int)] = [("WALL", 7), ("DOOR", 3), ("WINDOW", 5),
                                       ("OPENING", 30), ("DIMENSION", 1), ("TEXT", 2)]
        for (name, color) in layers {
            pair(0, "LAYER"); pair(2, name); pair(70, "0"); pair(62, "\(color)")
            pair(6, "CONTINUOUS")
        }
        pair(0, "ENDTAB"); pair(0, "ENDSEC")

        // BLOCKS (empty, required by some readers)
        pair(0, "SECTION"); pair(2, "BLOCKS"); pair(0, "ENDSEC")

        // ENTITIES
        pair(0, "SECTION"); pair(2, "ENTITIES")

        func line(layer: String, _ a: (Float, Float), _ b: (Float, Float)) {
            pair(0, "LINE"); pair(8, layer)
            num(10, a.0); num(20, a.1); num(30, 0)
            num(11, b.0); num(21, b.1); num(31, 0)
        }
        func text(_ string: String, at p: (Float, Float), height: Float = 4) {
            pair(0, "TEXT"); pair(8, "TEXT")
            num(10, p.0); num(20, p.1); num(30, 0)
            num(40, height); pair(1, string)
        }

        for seg in segs {
            line(layer: seg.kind.uppercased(), pt(seg.start), pt(seg.end))
            if seg.kind == "wall" {
                let a = pt(seg.start), b = pt(seg.end)
                let mid = ((a.0 + b.0) / 2, (a.1 + b.1) / 2 + 3)
                text(Floorplan.feetInches(seg.lengthM * scale), at: mid)
            }
        }

        // Overall dimension lines (offset 12" outside the plan) with end ticks.
        let off: Float = 12, tick: Float = 3
        // Width, below
        line(layer: "DIMENSION", (0, -off), (overallW, -off))
        line(layer: "DIMENSION", (0, -off - tick), (0, -off + tick))
        line(layer: "DIMENSION", (overallW, -off - tick), (overallW, -off + tick))
        text(Floorplan.feetInches((maxX - minX) * scale),
             at: (overallW / 2 - 12, -off - 9), height: 5)
        // Depth, left
        line(layer: "DIMENSION", (-off, 0), (-off, overallD))
        line(layer: "DIMENSION", (-off - tick, 0), (-off + tick, 0))
        line(layer: "DIMENSION", (-off - tick, overallD), (-off + tick, overallD))
        text(Floorplan.feetInches((maxZ - minZ) * scale),
             at: (-off - 30, overallD / 2), height: 5)

        let sum = Floorplan.summary(for: room, scale: scale)
        text("CEILING \(Floorplan.feetInches(sum.ceilingHeightM))  AREA ~\(Int(sum.floorAreaSqFtEstimate.rounded())) SF (EST)",
             at: (0, overallD + 14), height: 5)
        text("FIELD VERIFY ALL DIMENSIONS - LIDAR SCAN, NOT SURVEY GRADE",
             at: (0, overallD + 22), height: 4)

        pair(0, "ENDSEC"); pair(0, "EOF")
        return out
    }
}
