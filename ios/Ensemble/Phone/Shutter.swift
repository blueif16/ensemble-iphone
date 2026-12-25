import SwiftUI

/// Writes something into a folder and says where it is
typealias Brings = @Sendable (URL) async throws -> URL

extension View {
    /// iOS's own camera over everything. `took` gets a photo's name, and what writes it: that is done behind the main actor, since it is large
    func shutter(_ on: Binding<Bool>, took: @escaping (String, @escaping Brings) -> Void) -> some View { modifier(Shutter(on: on, took: took)) }
}

#if os(iOS)
import AVFoundation

/// This phone has a camera
var hasCamera: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }
/// iOS asks once. After a refusal only the phone's Settings change it
func mayUseCamera() async -> Bool { await AVCaptureDevice.requestAccess(for: .video) }

private struct Shutter: ViewModifier {
    @Binding var on: Bool
    let took: (String, @escaping Brings) -> Void
    func body(content: Content) -> some View { content.fullScreenCover(isPresented: $on) { Viewfinder(on: $on, took: took).ignoresSafeArea() } }
}

/// It takes photos and no films: those would need the microphone too
private struct Viewfinder: UIViewControllerRepresentable {
    @Binding var on: Bool
    let took: (String, @escaping Brings) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let its = UIImagePickerController()
        its.sourceType = .camera
        its.delegate = context.coordinator
        return its
    }
    func updateUIViewController(_ its: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Finger {
        Finger { photo in
            if let photo {
                let name = "IMG_\(Self.now).jpg"
                took(name) { folder in
                    guard let data = photo.jpegData(compressionQuality: 0.95) else { throw CocoaError(.fileReadCorruptFile) }
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    let file = folder.appending(path: name)
                    try data.write(to: file, options: Handed.closed)
                    return file
                }
            }
            on = false
        }
    }

    /// 20261225_140312, as cameras name what they take
    private static var now: String {
        Date.now.formatted(.verbatim(
            "\(year: .defaultDigits)\(month: .twoDigits)\(day: .twoDigits)_\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)",
            locale: Locale(identifier: "en_US_POSIX"), timeZone: .current, calendar: Calendar(identifier: .gregorian)))
    }

    final class Finger: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let done: (UIImage?) -> Void
        init(_ done: @escaping (UIImage?) -> Void) { self.done = done }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) { done(info[.originalImage] as? UIImage) }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { done(nil) }
    }
}
#else
var hasCamera: Bool { true }
func mayUseCamera() async -> Bool { false }

private struct Shutter: ViewModifier {
    @Binding var on: Bool
    let took: (String, @escaping Brings) -> Void
    func body(content: Content) -> some View { content }
}
#endif
