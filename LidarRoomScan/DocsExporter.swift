import Foundation
import RoomPlan
import UIKit

/// Dimensioned floorplan as PDF (17x11 in sheet) and PNG.
/// Ft-in labels, graphic scale bar, field-verify stamp.
enum DocsExporter {

    private static func drawPlan(in rect: CGRect, room: CapturedRoom,
                                 scale: Float) {
        let segs = Floorplan.segments(for: room)
        let sum = Floorplan.summary(for: room, scale: scale)
        UIColor.white.setFill()
        UIRectFill(rect)
        let title = "Floorplan  \(Floorplan.feetInches(sum.overallWidthM)) x \(Floorplan.feetInches(sum.overallDepthM))  ceiling \(Floorplan.feetInches(sum.ceilingHeightM))  ~\(Int(sum.floorAreaSqFtEstimate.rounded())) sq ft (est)"
        title.draw(at: CGPoint(x: rect.minX + 36, y: rect.minY + 24),
                   withAttributes: [.font: UIFont.boldSystemFont(ofSize: 22),
                                    .foregroundColor: UIColor.black])
        "FIELD VERIFY ALL DIMENSIONS - LiDAR scan, not survey grade (typically +/-3/8-3/4 in)"
            .draw(at: CGPoint(x: rect.minX + 36, y: rect.minY + 54),
                  withAttributes: [.font: UIFont.systemFont(ofSize: 14),
                                   .foregroundColor: UIColor.red])
        guard !segs.isEmpty else { return }
        var minX: Float = .greatestFiniteMagnitude, maxX: Float = -.greatestFiniteMagnitude
        var minZ: Float = .greatestFiniteMagnitude, maxZ: Float = -.greatestFiniteMagnitude
        for seg in segs {
            for p in [seg.start, seg.end] {
                minX = min(minX, p.x); maxX = max(maxX, p.x)
                minZ = min(minZ, p.y); maxZ = max(maxZ, p.y)
            }
        }
        let margin: CGFloat = 70
        let availW = rect.width - margin * 2
        let availH = rect.height - margin * 2 - 60
        let spanX = CGFloat(max(maxX - minX, 0.1)) * CGFloat(scale)
        let spanZ = CGFloat(max(maxZ - minZ, 0.1)) * CGFloat(scale)
        let ptsPerMeter = min(availW / spanX, availH / spanZ)
        func pt(_ p: SIMD2<Float>) -> CGPoint {
            CGPoint(x: rect.minX + margin + CGFloat(p.x - minX) * CGFloat(scale) * ptsPerMeter,
                    y: rect.minY + margin + 60 + CGFloat(p.y - minZ) * CGFloat(scale) * ptsPerMeter)
        }
        let colors: [String: UIColor] = ["wall": .black,
                                         "door": UIColor(red: 0.1, green: 0.62, blue: 0.29, alpha: 1),
                                         "window": UIColor(red: 0.1, green: 0.44, blue: 0.83, alpha: 1),
                                         "opening": UIColor(red: 0.88, green: 0.48, blue: 0, alpha: 1)]
        for seg in segs {
            let path = UIBezierPath()
            path.move(to: pt(seg.start))
            path.addLine(to: pt(seg.end))
            path.lineWidth = seg.kind == "wall" ? 5 : 3
            path.lineCapStyle = .round
            (colors[seg.kind] ?? .gray).setStroke()
            path.stroke()
            if seg.kind == "wall" {
                let a = pt(seg.start), b = pt(seg.end)
                let label = Floorplan.feetInches(seg.lengthM * scale)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 15),
                    .foregroundColor: UIColor.darkGray]
                let size = label.size(withAttributes: attrs)
                label.draw(at: CGPoint(x: (a.x + b.x) / 2 - size.width / 2,
                                       y: (a.y + b.y) / 2 - size.height - 4),
                           withAttributes: attrs)
            }
        }
        // Graphic scale bar: 5 ft.
        let barY = rect.maxY - 44
        let barX = rect.minX + 36
        let fiveFt = ptsPerMeter * 1.524
        for i in 0..<5 {
            let segRect = CGRect(x: barX + fiveFt * CGFloat(i) / 5, y: barY,
                                 width: fiveFt / 5, height: 8)
            (i % 2 == 0 ? UIColor.black : UIColor.white).setFill()
            UIRectFill(segRect)
            UIColor.black.setStroke()
            UIBezierPath(rect: segRect).stroke()
        }
        "0        5'-0\"  (graphic scale at sheet size; verify before scaling off print)"
            .draw(at: CGPoint(x: barX, y: barY + 12),
                  withAttributes: [.font: UIFont.systemFont(ofSize: 12),
                                   .foregroundColor: UIColor.black])
    }

    static func pdfData(for room: CapturedRoom, scale: Float = 1) -> Data {
        let page = CGRect(x: 0, y: 0, width: 1224, height: 792)  // 17x11 in @72pt
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        return renderer.pdfData { ctx in
            ctx.beginPage()
            drawPlan(in: page, room: room, scale: scale)
        }
    }

    static func pngData(for room: CapturedRoom, scale: Float = 1) -> Data? {
        let size = CGSize(width: 2200, height: 1700)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { _ in
            drawPlan(in: CGRect(origin: .zero, size: size), room: room, scale: scale)
        }
        return image.pngData()
    }
}
