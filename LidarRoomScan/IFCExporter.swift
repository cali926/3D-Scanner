import Foundation
import RoomPlan
import simd

/// IFC4 STEP (ISO 10303-21) writer: project/site/building/storey/space +
/// IfcWall / IfcDoor / IfcWindow / IfcOpeningElement /
/// IfcBuildingElementProxy as extruded rectangle solids, meters.
/// Revit route: Link IFC (IFC4 is link-only in Revit per Autodesk),
/// then save as .rvt there. Native .rvt cannot be written on iOS.
enum IFCExporter {

    static func ifc(for room: CapturedRoom, scale: Float = 1) -> String {
        var lines: [String] = []
        var nextID = 0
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
        func str(_ s: String) -> String {
            "'" + s.replacingOccurrences(of: "'", with: "''") + "'"
        }
        // Deterministic 22-char IFC GlobalId.
        func gid(_ seed: Int) -> String {
            let chars = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz_$")
            var x = UInt64(seed &+ 1) &* 2654435761
            var out = ""
            for _ in 0..<22 {
                x = x &* 6364136223846793005 &+ 1442695040888963407
                out.append(chars[Int((x >> 33) % 64)])
            }
            return "'\(out)'"
        }
        func point(_ v: SIMD3<Float>) -> Int {
            add("IFCCARTESIANPOINT((\(num(v.x)),\(num(v.y)),\(num(v.z))))")
        }
        func direction(_ v: SIMD3<Float>) -> Int {
            add("IFCDIRECTION((\(num(v.x)),\(num(v.y)),\(num(v.z))))")
        }
        func placement(origin: SIMD3<Float>, axisZ: SIMD3<Float>,
                       refX: SIMD3<Float>) -> Int {
            let p = point(origin)
            let z = direction(axisZ)
            let x = direction(refX)
            return add("IFCAXIS2PLACEMENT3D(#\(p),#\(z),#\(x))")
        }
        let worldPlacement = placement(origin: .zero, axisZ: SIMD3(0, 0, 1),
                                       refX: SIMD3(1, 0, 0))
        // Scan (x, y-up, z-south) -> IFC (x, -z north, y-up).
        func ifcVec(_ v: SIMD3<Float>) -> SIMD3<Float> { SIMD3(v.x, -v.z, v.y) }

        // Owner history
        let person = add("IFCPERSON($,$,'Scanner',$,$,$,$,$)")
        let org = add("IFCORGANIZATION($,'3D Space Scanner',$,$,$)")
        let personOrg = add("IFCPERSONANDORGANIZATION(#\(person),#\(org),$)")
        let app = add("IFCAPPLICATION(#\(org),'1.0','3D Space Scanner','3DSpaceScanner')")
        let stamp = Int(Date().timeIntervalSince1970)
        let owner = add("IFCOWNERHISTORY(#\(personOrg),#\(app),$,.ADDED.,\(stamp),$,$,\(stamp))")

        // Units (SI meters; Revit displays imperial per project settings)
        let lengthUnit = add("IFCSIUNIT(*,.LENGTHUNIT.,$,.METRE.)")
        let areaUnit = add("IFCSIUNIT(*,.AREAUNIT.,$,.SQUARE_METRE.)")
        let volumeUnit = add("IFCSIUNIT(*,.VOLUMEUNIT.,$,.CUBIC_METRE.)")
        let angleUnit = add("IFCSIUNIT(*,.PLANEANGLEUNIT.,$,.RADIAN.)")
        let units = add("IFCUNITASSIGNMENT((#\(lengthUnit),#\(areaUnit),#\(volumeUnit),#\(angleUnit)))")
        let context = add("IFCGEOMETRICREPRESENTATIONCONTEXT($,'Model',3,1.0E-5,#\(worldPlacement),$)")

        let project = add("IFCPROJECT(\(gid(1)),#\(owner),'LiDAR Room Scan',$,$,$,$,(#\(context)),#\(units))")

        func localPlacement() -> Int {
            add("IFCLOCALPLACEMENT($,#\(worldPlacement))")
        }
        let site = add("IFCSITE(\(gid(2)),#\(owner),'Site',$,$,#\(localPlacement()),$,$,.ELEMENT.,$,$,$,$,$)")
        let building = add("IFCBUILDING(\(gid(3)),#\(owner),'Building',$,$,#\(localPlacement()),$,$,.ELEMENT.,$,$,$)")
        let storey = add("IFCBUILDINGSTOREY(\(gid(4)),#\(owner),'Level 1',$,$,#\(localPlacement()),$,$,.ELEMENT.,0.0)")
        let sum = Floorplan.summary(for: room, scale: scale)
        let space = add("IFCSPACE(\(gid(5)),#\(owner),'Scanned Room',\(str("Overall \(Floorplan.feetInches(sum.overallWidthM)) x \(Floorplan.feetInches(sum.overallDepthM)), ceiling \(Floorplan.feetInches(sum.ceilingHeightM)) - FIELD VERIFY")),$,#\(localPlacement()),$,$,.ELEMENT.,.INTERNAL.,$)")
        _ = add("IFCRELAGGREGATES(\(gid(6)),#\(owner),$,$,#\(project),(#\(site)))")
        _ = add("IFCRELAGGREGATES(\(gid(7)),#\(owner),$,$,#\(site),(#\(building)))")
        _ = add("IFCRELAGGREGATES(\(gid(8)),#\(owner),$,$,#\(building),(#\(storey)))")
        _ = add("IFCRELAGGREGATES(\(gid(9)),#\(owner),$,$,#\(storey),(#\(space)))")

        // Elements as extruded solids in IFC coords.
        var elementIDs: [Int] = []
        let boxes = Exporters.boxes(for: room, scale: scale)
        for (i, b) in boxes.enumerated() {
            // Local frame: X = element width axis, Z = up, profile in XY.
            let up = ifcVec(b.axisY)
            let refX = ifcVec(b.axisX)
            let origin = ifcVec(b.center) - up * (b.dims.y / 2)
            let place = placement(origin: origin, axisZ: up, refX: refX)
            let localPlace = add("IFCLOCALPLACEMENT($,#\(place))")
            let profilePlace = add("IFCAXIS2PLACEMENT2D(#\(add("IFCCARTESIANPOINT((0.0,0.0))")),$)")
            let profile = add("IFCRECTANGLEPROFILEDEF(.AREA.,$,#\(profilePlace),\(num(b.dims.x)),\(num(b.dims.z)))")
            let extrudeDir = direction(SIMD3(0, 0, 1))
            let solidPlace = placement(origin: .zero, axisZ: SIMD3(0, 0, 1),
                                       refX: SIMD3(1, 0, 0))
            let solid = add("IFCEXTRUDEDAREASOLID(#\(profile),#\(solidPlace),#\(extrudeDir),\(num(b.dims.y)))")
            let shapeRep = add("IFCSHAPEREPRESENTATION(#\(context),'Body','SweptSolid',(#\(solid)))")
            let prodShape = add("IFCPRODUCTDEFINITIONSHAPE($,$,(#\(shapeRep)))")
            let dimsNote = "\(Floorplan.feetInches(b.dims.x)) x \(Floorplan.feetInches(b.dims.y))"
            let common = "\(gid(100 + i)),#\(owner),\(str(b.name)),\(str(dimsNote)),$,#\(localPlace),#\(prodShape)"
            let id: Int
            switch b.kind {
            case "wall":
                id = add("IFCWALL(\(common),$,$)")
            case "door":
                id = add("IFCDOOR(\(common),$,\(num(b.dims.y)),\(num(b.dims.x)),$,$,$)")
            case "window":
                id = add("IFCWINDOW(\(common),$,\(num(b.dims.y)),\(num(b.dims.x)),$,$,$)")
            case "opening":
                id = add("IFCOPENINGELEMENT(\(common),$,$)")
            default:
                id = add("IFCBUILDINGELEMENTPROXY(\(common),$,$)")
            }
            elementIDs.append(id)
        }
        if !elementIDs.isEmpty {
            let list = elementIDs.map { "#\($0)" }.joined(separator: ",")
            _ = add("IFCRELCONTAINEDINSPATIALSTRUCTURE(\(gid(10)),#\(owner),$,$,(\(list)),#\(storey))")
        }

        let date = ISO8601DateFormatter().string(from: Date())
        var out = """
        ISO-10303-21;
        HEADER;
        FILE_DESCRIPTION(('ViewDefinition [ReferenceView]'),'2;1');
        FILE_NAME('model.ifc','\(date)',('3D Space Scanner'),(''),'3D Space Scanner','','');
        FILE_SCHEMA(('IFC4'));
        ENDSEC;
        DATA;

        """
        out += lines.joined(separator: "\n")
        out += "\nENDSEC;\nEND-ISO-10303-21;\n"
        return out
    }
}
