import SwiftUI

/// The camera at the code beside a computer's number; `found` gets what the code says. A page over the one with the field for the number: that is the way
/// when the camera can't be had.
struct CodeCamera: View {
    let found: (String) -> Void
    @Environment(\.edges) private var edges
    @State private var allowed: Bool?
    @State private var failed = false

    /// Where the code goes: four corners, 232 wide
    private static let corners = Path(svg: "M2 50V34A32 32 0 0 1 34 2H50M182 2h16a32 32 0 0 1 32 32v16M230 182v16a32 32 0 0 1-32 32h-16M50 230H34A32 32 0 0 1 2 198v-16")
        .strokedPath(StrokeStyle(lineWidth: 3.5, lineCap: .round))

    var body: some View {
        let sees = allowed == true && !failed
        ZStack {
            Color(light: 0x0E1416, dark: 0x0E1416)
            if sees {
                Lens(found: found) { failed = true }
                Drawn(path: Self.corners, box: CGRect(x: 0, y: 0, width: 232, height: 232)).fill(.you).frame(width: 300, height: 300).allowsHitTesting(false).accessibilityHidden(true)
            } else if allowed != nil {
                Text(failed ? sentences(W.failed, W.numberLead) : W.numberLead).type(.body).foregroundStyle(.white).multilineTextAlignment(.center).padding(32)
            }
        }
        .overlay(alignment: .bottom) {
            if sees {
                Text(W.atCode).type(.body).foregroundStyle(.white).multilineTextAlignment(.center).padding(.horizontal, Space.inside).padding(.vertical, 8)
                    .background(.overPicture, in: .rect(cornerRadius: Radius.picture, style: .continuous)).padding(.horizontal, 32).padding(.bottom, PlacesBar.floor(edges) + 40)
            }
        }
        .ignoresSafeArea()
        .withoutClock()
        .task { allowed = await Self.ask() }
    }
}

#if os(iOS)
import AVFoundation
import VisionKit

extension CodeCamera {
    /// Whether this phone can read codes at all
    static var works: Bool { DataScannerViewController.isSupported }
    private static func ask() async -> Bool {
        _ = await AVCaptureDevice.requestAccess(for: .video)
        return DataScannerViewController.isAvailable
    }
}

private struct Lens: UIViewControllerRepresentable {
    let found: (String) -> Void
    let fails: () -> Void

    func makeUIViewController(context: Context) -> Sight { Sight(context.coordinator) }
    func updateUIViewController(_ sight: Sight, context: Context) {}
    static func dismantleUIViewController(_ sight: Sight, coordinator: Eye) { sight.lens.stopScanning() }
    func makeCoordinator() -> Eye { Eye(found: found, fails: fails) }

    /// The camera's view stands in one of ours, which hears when it is there: only then it may begin.
    final class Sight: UIViewController {
        let lens = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], isHighlightingEnabled: true)
        private let eye: Eye

        init(_ eye: Eye) {
            self.eye = eye
            super.init(nibName: nil, bundle: nil)
            lens.delegate = eye
        }
        required init?(coder: NSCoder) { return nil }

        override func viewDidLoad() {
            super.viewDidLoad()
            addChild(lens)
            lens.view.frame = view.bounds
            lens.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(lens.view)
            lens.didMove(toParent: self)
        }
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            do { try lens.startScanning() } catch { eye.fails() }
        }
    }

    final class Eye: NSObject, DataScannerViewControllerDelegate {
        let found: (String) -> Void, fails: () -> Void
        private var had = false
        init(found: @escaping (String) -> Void, fails: @escaping () -> Void) { (self.found, self.fails) = (found, fails) }

        func dataScanner(_ lens: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) { fails() }

        // Any other code in sight is passed over: only one of a computer's stops the camera
        func dataScanner(_ lens: DataScannerViewController, didAdd added: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let code) in added {
                guard !had, let text = code.payloadStringValue, Link.readCode(text) != nil else { continue }
                had = true
                found(text)
            }
        }
    }
}
#else
extension CodeCamera {
    static var works: Bool { true }
    private static func ask() async -> Bool { false }
}
private struct Lens: View {
    let found: (String) -> Void
    let fails: () -> Void
    var body: some View { Color.black }
}
#endif
