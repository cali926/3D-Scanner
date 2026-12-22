import Foundation
import RoomPlan

/// In-app DWG export via vendored LibreDWG (GPL-3.0, see
/// Vendor/LibreDWG/COPYING). DXF is generated in memory, written to a
/// temp file, converted to R2000 DWG by LibreDWG, shared directly.
/// No Mac step.
enum DWGConverter {
    enum DWGError: LocalizedError {
        case conversionFailed(Int32)
        var errorDescription: String? {
            switch self {
            case .conversionFailed(let code):
                return "DWG conversion failed (LibreDWG error \(code)). DXF export still works."
            }
        }
    }

    static func dwgData(for room: CapturedRoom, scale: Float = 1) throws -> Data {
        let dxf = CADExporter.dxf(for: room, scale: scale)
        let tmp = FileManager.default.temporaryDirectory
        let dxfURL = tmp.appendingPathComponent("floorplan-\(UUID().uuidString).dxf")
        let dwgURL = tmp.appendingPathComponent("floorplan-\(UUID().uuidString).dwg")
        defer {
            try? FileManager.default.removeItem(at: dxfURL)
            try? FileManager.default.removeItem(at: dwgURL)
        }
        try dxf.write(to: dxfURL, atomically: true, encoding: .utf8)
        let code = lidarscan_dxf_to_dwg(dxfURL.path, dwgURL.path)
        guard code == 0 else { throw DWGError.conversionFailed(code) }
        return try Data(contentsOf: dwgURL)
    }
}
