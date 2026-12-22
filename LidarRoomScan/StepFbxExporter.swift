import Foundation
import RoomPlan
import simd

/// STEP AP214 + FBX 7.4 ASCII writers, hand-rolled (no Autodesk SDK).
enum StepFbxExporter {

    private static func f(_ v: Float) -> String { String(format: "%.6f", v) }

    // MARK: - STEP AP214 (manifold solid brep per element, inches)

    static func step(for room: CapturedRoom, scale: Float = 1) -> String {
        var lines: [String] = []
        var nextID = 0
        @discardableResult
        func add(_ body: String) -> Int {
            nextID += 1
            lines.append("#\(nextID)=\(body);")
            return nextID
        }
        func num(_ v: Float) -> String {
            var s = String(format: "%.6f", v)
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s += "0" }
            return s
        }
        let inch: Float = Exporters.inchesPerMeter
        // STEP coords: x east, y north (-z scan), z up (y scan), inches.
        func sp(_ v: SIMD3<Float>) -> SIMD3<Float> {
            SIMD3(v.x * inch, -v.z * inch, v.y * inch)
        }
        func cartesian(_ v: SIMD3<Float>) -> Int {
            add("CARTESIAN_POINT('',(\(num(v.x)),\(num(v.y)),\(num(v.z))))")
        }
        func direction(_ v: SIMD3<Float>) -> Int {
            let n = simd_normalize(v)
            return add("DIRECTION('',(\(num(n.x)),\(num(n.y)),\(num(n.z))))")
        }
        func axisPlacement(origin: SIMD3<Float>, axis: SIMD3<Float>,
                           ref: SIMD3<Float>) -> Int {
            add("AXIS2_PLACEMENT_3D('',#\(cartesian(origin)),#\(direction(axis)),#\(direction(ref)))")
        }

        // Units: inch via conversion from mm, radian, steradian.
        let dimLength = add("DIMENSIONAL_EXPONENTS(1.0,0.0,0.0,0.0,0.0,0.0,0.0)")
        let mm = add("(LENGTH_UNIT()NAMED_UNIT(*)SI_UNIT(.MILLI.,.METRE.))")
        let measure = add("LENGTH_MEASURE(25.4)")
        let measureWithUnit = add("MEASURE_WITH_UNIT(#\(measure),#\(mm))")
        let inchUnit = add("(CONVERSION_BASED_UNIT('INCH','INCH',#\(dimLength),#\(measureWithUnit))LENGTH_UNIT()NAMED_UNIT(#\(dimLength)))")
        let radian = add("(NAMED_UNIT(*)PLANE_ANGLE_UNIT()SI_UNIT($,.RADIAN.))")
        let steradian = add("(NAMED_UNIT(*)SI_UNIT($,.STERADIAN.)SOLID_ANGLE_UNIT())")
        let uncertainty = add("UNCERTAINTY_MEASURE_WITH_UNIT(LENGTH_MEASURE(0.001),#\(inchUnit),'DISTANCE_ACCURACY_VALUE','Maximum Tolerance')")
        let context = add("(GEOMETRIC_REPRESENTATION_CONTEXT(3)GLOBAL_UNCERTAINTY_ASSIGNED_CONTEXT((#\(uncertainty)))GLOBAL_UNIT_ASSIGNED_CONTEXT((#\(inchUnit),#\(radian),#\(steradian)))REPRESENTATION_CONTEXT('Context #1','3D Context with UNIT and UNCERTAINTY'))")
        let worldAxis = axisPlacement(origin: .zero, axis: SIMD3(0, 0, 1),
                                      ref: SIMD3(1, 0, 0))

        var brepIDs: [Int] = []
        let boxes = Exporters.boxes(for: room, scale: scale)
        // 12 edges of the corner ordering in ExportBox.corners.
        let edgePairs: [(Int, Int)] = [(0,1),(1,2),(2,3),(3,0),
                                       (4,5),(5,6),(6,7),(7,4),
                                       (0,4),(1,5),(2,6),(3,7)]
        for box in boxes {
            let corners = box.corners.map(sp)
            let vertexIDs = corners.map { c in
                add("VERTEX_POINT('',#\(cartesian(c)))")
            }
            var edgeIDs: [Int] = []
            for (a, b) in edgePairs {
                let dir = corners[b] - corners[a]
                let vec = add("VECTOR('',#\(direction(dir)),\(num(simd_length(dir))))")
                let line = add("LINE('',#\(cartesian(corners[a])),#\(vec))")
                edgeIDs.append(add("EDGE_CURVE('',#\(vertexIDs[a]),#\(vertexIDs[b]),#\(line),.T.)"))
            }
            func edgeIndex(_ a: Int, _ b: Int) -> (Int, Bool) {
                for (i, pair) in edgePairs.enumerated() {
                    if pair.0 == a && pair.1 == b { return (edgeIDs[i], true) }
                    if pair.0 == b && pair.1 == a { return (edgeIDs[i], false) }
                }
                return (edgeIDs[0], true)
            }
            var faceIDs: [Int] = []
            for face in ExportBox.faces {
                var oriented: [Int] = []
                for i in 0..<4 {
                    let (eid, forward) = edgeIndex(face[i], face[(i + 1) % 4])
                    oriented.append(add("ORIENTED_EDGE('',*,*,#\(eid),\(forward ? ".T." : ".F."))"))
                }
                let loop = add("EDGE_LOOP('',(\(oriented.map { "#\($0)" }.joined(separator: ","))))")
                let bound = add("FACE_OUTER_BOUND('',#\(loop),.T.)")
                let a = corners[face[0]], b = corners[face[1]], c = corners[face[2]]
                let normal = simd_normalize(simd_cross(b - a, c - a))
                let ref = simd_normalize(b - a)
                let plane = add("PLANE('',#\(axisPlacement(origin: a, axis: normal, ref: ref)))")
                faceIDs.append(add("ADVANCED_FACE('',(#\(bound)),#\(plane),.T.)"))
            }
            let shell = add("CLOSED_SHELL('',(\(faceIDs.map { "#\($0)" }.joined(separator: ","))))")
            brepIDs.append(add("MANIFOLD_SOLID_BREP('\(box.name)',#\(shell))"))
        }
        let items = (brepIDs + [worldAxis]).map { "#\($0)" }.joined(separator: ",")
        let representation = add("ADVANCED_BREP_SHAPE_REPRESENTATION('',(\(items)),#\(context))")
        let product = add("PRODUCT('LiDAR Room Scan','LiDAR Room Scan','',())")
        let formation = add("PRODUCT_FORMATION('','',#\(product),$)")
        let property = add("PROPERTY_DEFINITION('','',#\(formation))")
        _ = add("SHAPE_DEFINITION_REPRESENTATION(#\(property),#\(representation))")

        let date = ISO8601DateFormatter().string(from: Date())
        var out = """
        ISO-10303-21;
        HEADER;
        FILE_DESCRIPTION(('STEP AP214'),'1');
        FILE_NAME('model.step','\(date)',('3D Space Scanner'),(''),'3D Space Scanner','','');
        FILE_SCHEMA(('AUTOMOTIVE_DESIGN { 1 0 10303 214 3 1 1 }'));
        ENDSEC;
        DATA;

        """
        out += lines.joined(separator: "\n")
        out += "\nENDSEC;\nEND-ISO-10303-21;\n"
        return out
    }

    // MARK: - FBX 7.4 ASCII (inches, Y-up, UnitScaleFactor 2.54 cm/unit)

    static func fbx(for room: CapturedRoom, scale: Float = 1) -> String {
        let boxes = Exporters.boxes(for: room, scale: scale)
        let inch = Exporters.inchesPerMeter
        var out = """
        ; FBX 7.4.0 project file
        ; Created by 3D Space Scanner - units inches, Y-up
        FBXHeaderExtension:  {
            FBXHeaderVersion: 1003
            FBXVersion: 7400
            Creator: "3D Space Scanner"
        }
        GlobalSettings:  {
            Version: 1000
            Properties70:  {
                P: "UpAxis", "int", "Integer", "",1
                P: "UpAxisSign", "int", "Integer", "",1
                P: "FrontAxis", "int", "Integer", "",2
                P: "FrontAxisSign", "int", "Integer", "",1
                P: "CoordAxis", "int", "Integer", "",0
                P: "CoordAxisSign", "int", "Integer", "",1
                P: "UnitScaleFactor", "double", "Number", "",2.54
            }
        }
        Documents:  {
            Count: 1
            Document: 123456789, "Scene", "Scene" {
                RootNode: 0
            }
        }
        Definitions:  {
            Version: 100
            Count: \(boxes.count * 3)
            ObjectType: "Geometry" { Count: \(boxes.count) }
            ObjectType: "Model" { Count: \(boxes.count) }
            ObjectType: "Material" { Count: \(boxes.count) }
        }
        Objects:  {

        """
        func numList(_ values: [Float]) -> String {
            values.map { f($0) }.joined(separator: ",")
        }
        for (i, box) in boxes.enumerated() {
            let geomID = 1000 + i * 10
            let modelID = 1001 + i * 10
            let matID = 1002 + i * 10
            var verts: [Float] = []
            for c in box.corners { verts += [c.x * inch, c.y * inch, c.z * inch] }
            var polyIndex: [Int] = []
            for face in ExportBox.faces {
                polyIndex += [face[0], face[1], face[2], -face[3] - 1]
            }
            var normals: [Float] = []
            let corners = box.corners
            for face in ExportBox.faces {
                let n = simd_normalize(simd_cross(corners[face[1]] - corners[face[0]],
                                                  corners[face[2]] - corners[face[0]]))
                for _ in 0..<4 { normals += [n.x, n.y, n.z] }
            }
            let color = Exporters.color(for: box.kind)
            out += """
                Geometry: \(geomID), "Geometry::\(box.name)", "Mesh" {
                    Vertices: *24 {
                        a: \(numList(verts))
                    }
                    PolygonVertexIndex: *24 {
                        a: \(polyIndex.map(String.init).joined(separator: ","))
                    }
                    LayerElementNormal: 0 {
                        Version: 101
                        Name: ""
                        MappingInformationType: "ByPolygonVertex"
                        ReferenceInformationType: "Direct"
                        Normals: *72 {
                            a: \(numList(normals))
                        }
                    }
                    Layer: 0 {
                        Version: 100
                        LayerElement:  {
                            Type: "LayerElementNormal"
                            TypedIndex: 0
                        }
                    }
                }
                Model: \(modelID), "Model::\(box.name)", "Mesh" {
                    Version: 232
                    Properties70:  {
                        P: "InheritType", "enum", "", "",1
                    }
                    Shading: T
                    Culling: "CullingOff"
                }
                Material: \(matID), "Material::\(box.kind)", "" {
                    Version: 102
                    ShadingModel: "phong"
                    MultiLayer: 0
                    Properties70:  {
                        P: "DiffuseColor", "Color", "", "A",\(f(color.0)),\(f(color.1)),\(f(color.2))
                    }
                }

            """
        }
        out += "}\nConnections:  {\n"
        for i in boxes.indices {
            let geomID = 1000 + i * 10
            let modelID = 1001 + i * 10
            let matID = 1002 + i * 10
            out += "    C: \"OO\",\(geomID),\(modelID)\n"
            out += "    C: \"OO\",\(matID),\(modelID)\n"
            out += "    C: \"OO\",\(modelID),0\n"
        }
        out += "}\n"
        return out
    }
}
