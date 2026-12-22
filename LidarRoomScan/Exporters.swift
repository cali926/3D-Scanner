import Foundation
import RoomPlan
import simd

/// One oriented box per captured element. Scan space: x east, y up, z south, meters.
struct ExportBox {
    let name: String
    let kind: String
    let center: SIMD3<Float>
    let axisX: SIMD3<Float>
    let axisY: SIMD3<Float>
    let axisZ: SIMD3<Float>
    let dims: SIMD3<Float>   // width, height, depth (meters, calibrated)

    var corners: [SIMD3<Float>] {
        let signs: [(Float, Float, Float)] = [
            (-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),
            (-1,-1, 1),(1,-1, 1),(1,1, 1),(-1,1, 1)]
        return signs.map { s in
            center + axisX * (s.0 * dims.x / 2)
                   + axisY * (s.1 * dims.y / 2)
                   + axisZ * (s.2 * dims.z / 2)
        }
    }
    /// Outward-wound quads (verified: face normal dot face center > 0).
    static let faces: [[Int]] = [[0,3,2,1],[4,5,6,7],[0,1,5,4],
                                 [3,7,6,2],[0,4,7,3],[1,2,6,5]]
    var triangles: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] {
        let c = corners
        return ExportBox.faces.flatMap { f in
            [(c[f[0]], c[f[1]], c[f[2]]), (c[f[0]], c[f[2]], c[f[3]])]
        }
    }
}

enum Exporters {
    static let inchesPerMeter: Float = 39.3701

    static func boxes(for room: CapturedRoom, scale: Float = 1) -> [ExportBox] {
        func norm(_ v: SIMD3<Float>, fallback: SIMD3<Float>) -> SIMD3<Float> {
            let l = simd_length(v)
            return l > 0.0001 ? v / l : fallback
        }
        func box(name: String, kind: String, t: simd_float4x4,
                 dims: SIMD3<Float>, minDepth: Float) -> ExportBox {
            let ax = norm(SIMD3(t.columns.0.x, t.columns.0.y, t.columns.0.z),
                          fallback: SIMD3(1, 0, 0))
            var ay = norm(SIMD3(t.columns.1.x, t.columns.1.y, t.columns.1.z),
                          fallback: SIMD3(0, 1, 0))
            var az = norm(simd_cross(ax, ay), fallback: SIMD3(0, 0, 1))
            ay = norm(simd_cross(az, ax), fallback: SIMD3(0, 1, 0))
            az = norm(simd_cross(ax, ay), fallback: SIMD3(0, 0, 1))
            return ExportBox(
                name: name, kind: kind,
                center: SIMD3(t.columns.3.x, t.columns.3.y, t.columns.3.z) * scale,
                axisX: ax, axisY: ay, axisZ: az,
                dims: SIMD3(max(dims.x * scale, 0.01),
                            max(dims.y * scale, 0.01),
                            max(dims.z * scale, minDepth)))
        }
        var out: [ExportBox] = []
        for (i, s) in room.walls.enumerated() {
            out.append(box(name: "Wall_\(i + 1)", kind: "wall", t: s.transform,
                           dims: s.dimensions, minDepth: 0.10))  // ~4in wall
        }
        for (i, s) in room.doors.enumerated() {
            out.append(box(name: "Door_\(i + 1)", kind: "door", t: s.transform,
                           dims: s.dimensions, minDepth: 0.05))
        }
        for (i, s) in room.windows.enumerated() {
            out.append(box(name: "Window_\(i + 1)", kind: "window", t: s.transform,
                           dims: s.dimensions, minDepth: 0.05))
        }
        for (i, s) in room.openings.enumerated() {
            out.append(box(name: "Opening_\(i + 1)", kind: "opening", t: s.transform,
                           dims: s.dimensions, minDepth: 0.05))
        }
        for (i, o) in room.objects.enumerated() {
            out.append(box(name: "Object_\(i + 1)_\(o.category)", kind: "object",
                           t: o.transform, dims: o.dimensions, minDepth: 0.05))
        }
        return out
    }

    static func color(for kind: String) -> (Float, Float, Float) {
        switch kind {
        case "wall": return (0.85, 0.85, 0.85)
        case "door": return (0.10, 0.62, 0.29)
        case "window": return (0.10, 0.44, 0.83)
        case "opening": return (0.88, 0.48, 0.00)
        default: return (0.60, 0.50, 0.40)
        }
    }

    private static func f(_ v: Float) -> String { String(format: "%.6f", v) }
    private static func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
         .replacingOccurrences(of: "<", with: "&lt;")
         .replacingOccurrences(of: ">", with: "&gt;")
         .replacingOccurrences(of: "\"", with: "&quot;")
    }

    // MARK: - OBJ + MTL (inches; SketchUp/Blender/Rhino import)

    static func obj(for room: CapturedRoom, scale: Float = 1) -> String {
        var out = "# 3D Space Scanner - units: inches\nmtllib model.mtl\n"
        var base = 1
        for b in boxes(for: room, scale: scale) {
            out += "o \(b.name)\nusemtl \(b.kind)\n"
            for c in b.corners {
                out += "v \(f(c.x * inchesPerMeter)) \(f(c.y * inchesPerMeter)) \(f(c.z * inchesPerMeter))\n"
            }
            for face in ExportBox.faces {
                out += "f " + face.map { "\($0 + base)" }.joined(separator: " ") + "\n"
            }
            base += 8
        }
        return out
    }

    static func mtl() -> String {
        var out = "# 3D Space Scanner materials\n"
        for kind in ["wall", "door", "window", "opening", "object"] {
            let c = color(for: kind)
            out += "newmtl \(kind)\nKd \(f(c.0)) \(f(c.1)) \(f(c.2))\nKa 0.1 0.1 0.1\nKs 0 0 0\nd 1\n\n"
        }
        return out
    }

    // MARK: - STL (ASCII, inches - STL is unitless, import as inches)

    static func stl(for room: CapturedRoom, scale: Float = 1) -> String {
        var out = "solid 3DSpaceScanner_inches\n"
        for b in boxes(for: room, scale: scale) {
            for tri in b.triangles {
                let n = simd_normalize(simd_cross(tri.1 - tri.0, tri.2 - tri.0))
                out += " facet normal \(f(n.x)) \(f(n.y)) \(f(n.z))\n  outer loop\n"
                for v in [tri.0, tri.1, tri.2] {
                    out += "   vertex \(f(v.x * inchesPerMeter)) \(f(v.y * inchesPerMeter)) \(f(v.z * inchesPerMeter))\n"
                }
                out += "  endloop\n endfacet\n"
            }
        }
        out += "endsolid 3DSpaceScanner_inches\n"
        return out
    }

    // MARK: - PLY (ASCII, inches, vertex colors)

    static func ply(for room: CapturedRoom, scale: Float = 1) -> String {
        let bs = boxes(for: room, scale: scale)
        var verts: [(SIMD3<Float>, (Float, Float, Float))] = []
        var faces: [[Int]] = []
        for b in bs {
            let base = verts.count
            for c in b.corners { verts.append((c, color(for: b.kind))) }
            for face in ExportBox.faces { faces.append(face.map { $0 + base }) }
        }
        var out = "ply\nformat ascii 1.0\ncomment 3D Space Scanner units inches\n"
        out += "element vertex \(verts.count)\n"
        out += "property float x\nproperty float y\nproperty float z\n"
        out += "property uchar red\nproperty uchar green\nproperty uchar blue\n"
        out += "element face \(faces.count)\nproperty list uchar int vertex_indices\nend_header\n"
        for (v, c) in verts {
            out += "\(f(v.x * inchesPerMeter)) \(f(v.y * inchesPerMeter)) \(f(v.z * inchesPerMeter)) "
            out += "\(Int(c.0 * 255)) \(Int(c.1 * 255)) \(Int(c.2 * 255))\n"
        }
        for face in faces {
            out += "4 " + face.map(String.init).joined(separator: " ") + "\n"
        }
        return out
    }

    // MARK: - COLLADA DAE (meters, Z-up; SketchUp import route)

    static func dae(for room: CapturedRoom, scale: Float = 1) -> String {
        let bs = boxes(for: room, scale: scale)
        // Scan (x east, y up, z south) -> COLLADA Z-up (x, -z, y).
        func zup(_ v: SIMD3<Float>) -> SIMD3<Float> { SIMD3(v.x, -v.z, v.y) }
        var out = """
        <?xml version="1.0" encoding="utf-8"?>
        <COLLADA xmlns="http://www.collada.org/2005/11/COLLADASchema" version="1.4.1">
        <asset><contributor><authoring_tool>3D Space Scanner</authoring_tool></contributor>
        <unit name="meter" meter="1"/><up_axis>Z_UP</up_axis></asset>
        <library_effects>
        """
        for kind in ["wall", "door", "window", "opening", "object"] {
            let c = color(for: kind)
            out += "<effect id=\"fx-\(kind)\"><profile_COMMON><technique sid=\"common\">"
            out += "<lambert><diffuse><color>\(f(c.0)) \(f(c.1)) \(f(c.2)) 1</color></diffuse></lambert>"
            out += "</technique></profile_COMMON></effect>\n"
        }
        out += "</library_effects>\n<library_materials>\n"
        for kind in ["wall", "door", "window", "opening", "object"] {
            out += "<material id=\"mat-\(kind)\" name=\"\(kind)\"><instance_effect url=\"#fx-\(kind)\"/></material>\n"
        }
        out += "</library_materials>\n<library_geometries>\n"
        for (i, b) in bs.enumerated() {
            let pos = b.corners.map(zup).map { "\(f($0.x)) \(f($0.y)) \(f($0.z))" }
                .joined(separator: " ")
            var tris: [Int] = []
            for face in ExportBox.faces {
                tris += [face[0], face[1], face[2], face[0], face[2], face[3]]
            }
            out += "<geometry id=\"geom-\(i)\" name=\"\(xmlEscape(b.name))\"><mesh>"
            out += "<source id=\"pos-\(i)\"><float_array id=\"pos-\(i)-array\" count=\"24\">\(pos)</float_array>"
            out += "<technique_common><accessor source=\"#pos-\(i)-array\" count=\"8\" stride=\"3\">"
            out += "<param name=\"X\" type=\"float\"/><param name=\"Y\" type=\"float\"/><param name=\"Z\" type=\"float\"/>"
            out += "</accessor></technique_common></source>"
            out += "<vertices id=\"verts-\(i)\"><input semantic=\"POSITION\" source=\"#pos-\(i)\"/></vertices>"
            out += "<triangles material=\"mat-\(b.kind)\" count=\"12\">"
            out += "<input semantic=\"VERTEX\" source=\"#verts-\(i)\" offset=\"0\"/>"
            out += "<p>" + tris.map(String.init).joined(separator: " ") + "</p></triangles>"
            out += "</mesh></geometry>\n"
        }
        out += "</library_geometries>\n<library_visual_scenes>\n<visual_scene id=\"Scene\" name=\"Scene\">\n"
        for (i, b) in bs.enumerated() {
            out += "<node id=\"node-\(i)\" name=\"\(xmlEscape(b.name))\" type=\"NODE\">"
            out += "<instance_geometry url=\"#geom-\(i)\"><bind_material><technique_common>"
            out += "<instance_material symbol=\"mat-\(b.kind)\" target=\"#mat-\(b.kind)\"/>"
            out += "</technique_common></bind_material></instance_geometry></node>\n"
        }
        out += "</visual_scene></library_visual_scenes>\n"
        out += "<scene><instance_visual_scene url=\"#Scene\"/></scene>\n</COLLADA>\n"
        return out
    }

    // MARK: - GLB (binary glTF 2.0, meters, Y-up)

    static func glb(for room: CapturedRoom, scale: Float = 1) -> Data {
        let bs = boxes(for: room, scale: scale)
        var bin = Data()
        var bufferViews: [[String: Any]] = []
        var accessors: [[String: Any]] = []
        var meshes: [[String: Any]] = []
        var nodes: [[String: Any]] = []
        let kinds = ["wall", "door", "window", "opening", "object"]
        let materials: [[String: Any]] = kinds.map { kind in
            let c = color(for: kind)
            return ["name": kind,
                    "pbrMetallicRoughness": ["baseColorFactor": [c.0, c.1, c.2, 1],
                                             "metallicFactor": 0, "roughnessFactor": 0.9],
                    "doubleSided": true]
        }
        func align() { while bin.count % 4 != 0 { bin.append(0) } }
        func addView(_ data: Data, target: Int) -> Int {
            align()
            let offset = bin.count
            bin.append(data)
            bufferViews.append(["buffer": 0, "byteOffset": offset,
                                "byteLength": data.count, "target": target])
            return bufferViews.count - 1
        }
        for (i, b) in bs.enumerated() {
            // Duplicated verts per face for flat normals: 24 verts, 36 indices.
            var positions: [Float] = []
            var normals: [Float] = []
            var indices: [UInt32] = []
            let corners = b.corners
            for face in ExportBox.faces {
                let a = corners[face[0]], bb = corners[face[1]], cc = corners[face[2]]
                let n = simd_normalize(simd_cross(bb - a, cc - a))
                let base = UInt32(positions.count / 3)
                for idx in face {
                    let v = corners[idx]
                    positions += [v.x, v.y, v.z]
                    normals += [n.x, n.y, n.z]
                }
                indices += [base, base + 1, base + 2, base, base + 2, base + 3]
            }
            let posData = positions.withUnsafeBufferPointer { Data(buffer: $0) }
            let nrmData = normals.withUnsafeBufferPointer { Data(buffer: $0) }
            let idxData = indices.withUnsafeBufferPointer { Data(buffer: $0) }
            let posView = addView(posData, target: 34962)
            let nrmView = addView(nrmData, target: 34962)
            let idxView = addView(idxData, target: 34963)
            let xs = stride(from: 0, to: positions.count, by: 3).map { positions[$0] }
            let ys = stride(from: 1, to: positions.count, by: 3).map { positions[$0] }
            let zs = stride(from: 2, to: positions.count, by: 3).map { positions[$0] }
            accessors.append(["bufferView": posView, "componentType": 5126,
                              "count": 24, "type": "VEC3",
                              "min": [xs.min() ?? 0, ys.min() ?? 0, zs.min() ?? 0],
                              "max": [xs.max() ?? 0, ys.max() ?? 0, zs.max() ?? 0]])
            accessors.append(["bufferView": nrmView, "componentType": 5126,
                              "count": 24, "type": "VEC3"])
            accessors.append(["bufferView": idxView, "componentType": 5125,
                              "count": 36, "type": "SCALAR"])
            let a = accessors.count - 3
            meshes.append(["name": b.name, "primitives": [[
                "attributes": ["POSITION": a, "NORMAL": a + 1],
                "indices": a + 2,
                "material": kinds.firstIndex(of: b.kind) ?? 4]]])
            nodes.append(["name": b.name, "mesh": i])
        }
        align()
        let gltf: [String: Any] = [
            "asset": ["version": "2.0", "generator": "3D Space Scanner"],
            "scene": 0,
            "scenes": [["nodes": Array(0..<bs.count)]],
            "nodes": nodes, "meshes": meshes, "materials": materials,
            "accessors": accessors, "bufferViews": bufferViews,
            "buffers": [["byteLength": bin.count]]]
        var json = (try? JSONSerialization.data(withJSONObject: gltf)) ?? Data()
        while json.count % 4 != 0 { json.append(0x20) }
        var out = Data()
        func u32(_ v: UInt32) { var x = v.littleEndian; out.append(Data(bytes: &x, count: 4)) }
        u32(0x46546C67)                       // "glTF"
        u32(2)
        u32(UInt32(12 + 8 + json.count + 8 + bin.count))
        u32(UInt32(json.count)); u32(0x4E4F534A)   // JSON
        out.append(json)
        u32(UInt32(bin.count)); u32(0x004E4942)    // BIN\0
        out.append(bin)
        return out
    }

    // MARK: - CSV dimensions (imperial ft-in + inches + meters)

    static func csv(for room: CapturedRoom, scale: Float = 1) -> String {
        let sum = Floorplan.summary(for: room, scale: scale)
        func esc(_ s: String) -> String {
            s.contains(",") ? "\"\(s.replacingOccurrences(of: "\"", with: "\"\""))\"" : s
        }
        var out = "kind,width_ft_in,height_ft_in,depth_ft_in,width_in,height_in,depth_in,width_m,height_m,depth_m,center_x_m,center_y_m,center_z_m,confidence\n"
        let all = sum.walls + sum.doors + sum.windows + sum.openings + sum.objects
        for el in all {
            let row: [String] = [
                el.kind, Floorplan.feetInches(el.widthM),
                Floorplan.feetInches(el.heightM), Floorplan.feetInches(el.depthM),
                f(el.widthM * inchesPerMeter), f(el.heightM * inchesPerMeter),
                f(el.depthM * inchesPerMeter),
                f(el.widthM), f(el.heightM), f(el.depthM),
                f(el.center[0]), f(el.center[1]), f(el.center[2]), el.confidence]
            out += row.map(esc).joined(separator: ",") + "\n"
        }
        out += "\n# overall \(Floorplan.feetInches(sum.overallWidthM)) x \(Floorplan.feetInches(sum.overallDepthM)), ceiling \(Floorplan.feetInches(sum.ceilingHeightM)), floor area est \(Int(sum.floorAreaSqFtEstimate.rounded())) sq ft\n"
        out += "# FIELD VERIFY ALL DIMENSIONS - LiDAR scan, not survey grade\n"
        return out
    }

    // MARK: - Export README (native-format routes, honest)

    static let exportReadme = """
    3D Space Scanner export bundle
    ==============================
    FIELD VERIFY ALL DIMENSIONS. LiDAR/RoomPlan is typically +/-1-2 cm
    (3/8-3/4 in) per dimension; 1/16 in is NOT guaranteed.

    CAD
    ---
    floorplan.dxf   2D plan, inches, layered. Opens in AutoCAD, Bluebeam,
                    LibreCAD, QCAD, FreeCAD, SketchUp Pro (import).
    floorplan.dwg   R2000 DWG generated in-app (vendored LibreDWG,
                    GPL-3.0). No Mac conversion step.
    model.ifc       IFC4 BIM (walls/doors/windows/openings/objects as
                    extruded solids, meters). Revit: Insert > Link IFC
                    (IFC4 is link-only in Revit; open/convert in Revit if
                    you need editable elements), or open in ArchiCAD /
                    Vectorworks / FreeCAD / BIM viewers.

    REVIT (.rvt)    Native .rvt cannot be written by this app, free or on
                    iOS: RVT is Autodesk-proprietary and only Revit itself
                    (Windows) writes it. Route: import/link model.ifc in
                    Revit, then Save As .rvt. DXF also imports as CAD link.
    SKETCHUP (.skp) Native .skp is Trimble-proprietary; the official SDK
                    is desktop-only. Routes: (1) SketchUp File > Import
                    model.dae (best), model.ifc, floorplan.dxf, model.obj;
                    (2) on the Mac, ./json-to-skp.py dimensions.json writes
                    a real .skp via the free open-source OpenSKP writer
                    (reverse-engineered, SketchUp 2017 format, inches) -
                    verify in SketchUp before relying on it.
    ENSCAPE         Enscape has no standalone model file: it is a plugin
                    inside Revit / SketchUp / Rhino / ArchiCAD /
                    Vectorworks and renders the host model live. Route:
                    get the model into a host first (IFC into Revit, or
                    DAE/SKP into SketchUp), then start Enscape there.
                    Enscape standalone .exe/web exports are made from
                    inside the host, not from this app.

    3D
    --
    Room.usdz       Apple AR / Quick Look (parametric boxes or mesh).
    model.obj/.mtl  Inches. SketchUp Pro, Blender, Rhino, 3ds Max.
    model.stl       ASCII, inches (STL is unitless - import as inches).
    model.ply       ASCII, inches, vertex colors.
    model.dae       COLLADA, meters, Z-up. SketchUp import.
    model.glb       Binary glTF 2.0, meters, Y-up. Web/Blender/Unity.
    model.step      STEP AP214 manifold solids, inches.
    model.fbx       FBX 7.4 ASCII, inches, Y-up.

    DOCS
    ----
    floorplan.pdf / .png / .svg   Dimensioned plan, ft-in labels.
    dimensions.csv / .json        Every element, ft-in + inches + meters.
    """
}
