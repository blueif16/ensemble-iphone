import CoreTransferable
import PhotosUI
import SwiftUI

/// The plus beside what is written: from the camera, the photos, the files. What opens then is iOS's, so the app sees only what the person picks there.
struct AddFiles: View {
    /// Whose they are, as in `Parcels`
    let draft: String
    let computer: Computer
    /// On a ground of its own, beside others that have one
    var washed = false
    @Environment(Phone.self) private var phone
    @State private var shows: From?
    @State private var picked: [PhotosPickerItem] = []
    @State private var why: Why?

    private enum From { case camera, photos, files }
    /// Why nothing can be added now
    private enum Why: Hashable {
        case camera, words(String)
        var its: String { switch self { case .camera: W.cameraOff; case .words(let its): its } }
    }

    private var most: Int { (computer.takes ?? Takes()).count }
    private var left: Int { most - phone.parcels.of(draft).count }

    var body: some View {
        Menu {
            if hasCamera { row(W.takePhoto, .camera, .camera) }
            row(W.photos, .photo, .photos)
            row(W.aFile, .folder, .files)
        } label: {
            FixedIcon(.plus).foregroundStyle(.ink).frame(width: Size.touch, height: Size.touch).background { if washed { Color.clear.washed(in: .circle) } }.contentShape(.circle)
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel(W.addFiles)
        .photosPicker(isPresented: on(.photos), selection: $picked, maxSelectionCount: max(left, 1), matching: .any(of: [.images, .videos]), preferredItemEncoding: .current)
        .onChange(of: picked) {
            for one in picked { add(look: .picture) { try await OfPhotos.bring(one, into: $0) } }
            picked = []
        }
        .fileImporter(isPresented: on(.files), allowedContentTypes: [.data], allowsMultipleSelection: true) {
            guard case .success(let files) = $0 else { return }
            if files.count > left { why = .words(W.tooMany(most)) }
            for file in files.prefix(left) { add(file.lastPathComponent) { try await OfFiles.bring(file, into: $0) } }
        }
        .shutter(on(.camera)) { add($0, look: .picture, $1) }
        .givesWayToOther { (shows, why) = (nil, nil) }
        .alert(why?.its ?? "", isPresented: Binding { why != nil } set: { if !$0 { why = nil } }) {
            if why == .camera { Button(W.openSettings, action: openSettings) }
            Button(why == .camera ? W.cancel : W.ok, role: .cancel) {}
        }
    }

    private func row(_ words: String, _ icon: AppIcon.Name, _ from: From) -> some View {
        Button { open(from) } label: { Label { Text(words) } icon: { AppIcon.picture(icon, of: words) } }
    }

    private func on(_ from: From) -> Binding<Bool> { Binding { shows == from } set: { if !$0, shows == from { shows = nil } } }

    private func open(_ from: From) {
        if let its = phone.parcels.refuses(computer) { return why = .words(its) }
        if left < 1 { return why = .words(W.tooMany(most)) }
        guard from == .camera else { return shows = from }
        Task { if await mayUseCamera() { shows = .camera } else { why = .camera } }
    }

    private func add(_ name: String = "", look: Ready.Look = .other, _ bring: @escaping Brings) { phone.parcels.add(to: draft, for: computer, called: name, look: look, bring) }
}

/// A photo or a film out of the person's photos, as the file that it is there
nonisolated private struct OfPhotos: Transferable {
    let file: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie, importing: take)
        FileRepresentation(importedContentType: .image, importing: take)
    }
    // It is there only until this comes back
    @Sendable private static func take(_ its: ReceivedTransferredFile) async throws -> OfPhotos {
        OfPhotos(file: try Handed.copy(its.file, into: .temporaryDirectory.appending(path: UUID().uuidString)))
    }

    static func bring(_ one: PhotosPickerItem, into folder: URL) async throws -> URL {
        guard let its = try await one.loadTransferable(type: OfPhotos.self) else { throw CocoaError(.fileReadUnknown) }
        // Without `defer`: Swift 6.2 takes one for the main actor's, wherever it stands
        let copied = Result { try Handed.copy(its.file, into: folder) }
        try? FileManager.default.removeItem(at: its.file.deletingLastPathComponent())
        return try copied.get()
    }
}

/// A file out of Files, which may lie in iCloud, or with another app that gives it out only when it is asked
nonisolated private enum OfFiles {
    static func bring(_ file: URL, into folder: URL) async throws -> URL {
        let opened = file.startAccessingSecurityScopedResource()
        let wish = NSFileAccessIntent.readingIntent(with: file)
        let copied = await withCheckedContinuation { back in
            // Waits for it without holding a thread
            NSFileCoordinator().coordinate(with: [wish], queue: OperationQueue()) { error in
                back.resume(returning: Result {
                    if let error { throw error }
                    return try Handed.copy(wish.url, into: folder)
                })
            }
        }
        if opened { file.stopAccessingSecurityScopedResource() }
        return try copied.get()
    }
}
