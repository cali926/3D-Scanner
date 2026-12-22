import SwiftUI
import RoomPlan

/// Bridges Apple's RoomCaptureView (UIKit) into SwiftUI.
struct RoomCaptureRepresentable: UIViewRepresentable {
    let manager: ScanManager

    func makeUIView(context: Context) -> RoomCaptureView {
        manager.captureView
    }

    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}
}

/// Bridges UIActivityViewController for sharing exported files.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
