import Foundation
import RoomPlan

/// Owns the RoomCaptureView and receives the processed CapturedRoom.
/// RoomPlan requires a LiDAR-equipped iPhone/iPad Pro on iOS 16+;
/// this app targets iOS 17+.
final class ScanManager: NSObject, ObservableObject, RoomCaptureViewDelegate {

    enum State: Equatable {
        case idle
        case scanning
        case processing
        case done
        case failed(String)
    }

    override init() { super.init() }
    required init?(coder: NSCoder) { super.init() }
    func encode(with coder: NSCoder) {}

    @Published var state: State = .idle
    @Published var room: CapturedRoom?

    /// True only on LiDAR devices that support RoomPlan.
    static var isSupported: Bool { RoomCaptureSession.isSupported }

    private(set) lazy var captureView: RoomCaptureView = {
        let view = RoomCaptureView(frame: .zero)
        view.delegate = self
        return view
    }()

    func startScan() {
        room = nil
        state = .scanning
        let configuration = RoomCaptureSession.Configuration()
        captureView.captureSession.run(configuration: configuration)
    }

    /// Stops capture; RoomPlan then post-processes and calls
    /// captureView(didPresent:error:) with the final CapturedRoom.
    func finishScan() {
        state = .processing
        captureView.captureSession.stop()
    }

    func reset() {
        room = nil
        state = .idle
    }

    // MARK: - RoomCaptureViewDelegate

    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData,
                     error: Error?) -> Bool {
        // Let RoomPlan post-process and present its 3D preview.
        return true
    }

    func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let error {
                self.state = .failed(error.localizedDescription)
            } else {
                self.room = processedResult
                self.state = .done
            }
        }
    }
}
