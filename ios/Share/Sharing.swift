import AVFoundation
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

/// What another app shares, until the person sends it: its files, copied into the folder that the app reads too, and where they go. The computers and chats
/// are what the app has left there. Nobody is asked anything from here.
@Observable
final class Sharing {
    nonisolated struct Thing: Identifiable {
        let id: Int
        var name: String
        /// A photo or a film
        let isSeen: Bool
        /// There is none until it is copied
        var bytes: Int?
        /// As the message names it: `0/IMG_2041.HEIC`
        var file = ""
        var image: CGImage?
        var seconds: Double?
        var error: String?
    }
    nonisolated enum Goes: Hashable { case new(on: String), chat(String) }

    let to: Handed.To?
    private(set) var things: [Thing] = []
    /// A new chat at first: an agent can't unsee a photo that went into the wrong one
    var goes: Goes
    var words = ""
    /// The computer it goes to, once it is sent
    private(set) var sent: Handed.To.Computer?
    private var failed: String?

    @ObservationIgnored private let handed: Handed?
    @ObservationIgnored private let id = UUID().uuidString.lowercased()

    init(_ given: [NSItemProvider], _ handed: Handed? = .shared) {
        self.handed = handed
        to = handed?.to
        goes = .new(on: to?.computers.first?.id ?? "")
        guard let handed, refuses == nil else { return }
        handed.begin()
        for (n, its) in given.enumerated() { bring(its, n, handed.half(id).appending(path: "\(n)")) }
    }

    /// Why nothing goes from this phone, and what to do about it
    var refuses: (title: String, words: String)? {
        guard let to, !to.computers.isEmpty else { return (W.notConnected, W.notConnectedBody) }
        if !to.may { return (W.thisPhone, W.onlyLook) }
        return to.isSignedOut ? (W.notSignedIn, W.notSignedInBody) : nil
    }

    // ---------- what is shared ----------

    private func bring(_ its: NSItemProvider, _ n: Int, _ folder: URL) {
        let type = Self.best(its.registeredTypeIdentifiers.compactMap { UTType($0) }), isSeen = type.map { $0.conforms(to: .image) || $0.conforms(to: .movie) } ?? false
        things.append(Thing(id: n, name: its.suggestedName ?? "", isSeen: isSeen))
        Task {
            var one = Thing(id: n, name: its.suggestedName ?? "", isSeen: isSeen)
            do {
                let file = try await Self.copied(its, type ?? .data, into: folder)
                (one.name, one.file) = (file.lastPathComponent, "\(n)/\(file.lastPathComponent)")
                // A folder has none
                guard let bytes = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize else { throw CocoaError(.fileReadUnknown) }
                if isSeen { (one.image, one.seconds) = await Self.look(file) }
                (one.bytes, one.error) = (bytes, bytes == 0 ? W.emptyFile : nil)
            } catch { one.error = (error as? CocoaError)?.code == .fileWriteOutOfSpace ? W.noSpace : W.cantRead }
            // Taken out meanwhile
            guard let at = things.firstIndex(where: { $0.id == n }) else { return drop(n) }
            things[at] = one
        }
    }

    /// The other app names the best first, and beside the file it may have its address or a form of its own, which are no files
    static func best(_ all: [UTType]) -> UTType? {
        let files = all.filter { $0.conforms(to: .data) && !$0.conforms(to: .url) }
        return files.first { $0.preferredFilenameExtension != nil } ?? files.first
    }

    /// The file is there only until the closure comes back, so it is copied in it
    private static func copied(_ its: NSItemProvider, _ type: UTType, into folder: URL) async throws -> URL {
        try await withCheckedThrowingContinuation { back in
            _ = its.loadFileRepresentation(forTypeIdentifier: type.identifier) { file, error in
                back.resume(with: Result {
                    guard let file else { throw error ?? CocoaError(.fileReadUnknown) }
                    return try Handed.copy(file, into: folder)
                })
            }
        }
    }

    /// Small, by the system's own hand: a sheet over another app has little memory. Twice as large as the square, since a wide one is cut to it
    @concurrent private nonisolated static func look(_ file: URL) async -> (CGImage?, Double?) {
        let wish = QLThumbnailGenerator.Request(fileAt: file, size: CGSize(width: 200, height: 200), scale: 3, representationTypes: .thumbnail)
        let image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: wish).cgImage
        guard UTType(filenameExtension: file.pathExtension)?.conforms(to: .movie) == true else { return (image, nil) }
        return (image, try? await AVURLAsset(url: file).load(.duration).seconds)
    }

    func remove(_ n: Int) {
        things.removeAll { $0.id == n }
        drop(n)
    }

    private func drop(_ n: Int) { if let handed { try? FileManager.default.removeItem(at: handed.half(id).appending(path: "\(n)")) } }

    // ---------- where it goes ----------

    var computer: Handed.To.Computer? {
        let its = switch goes { case .new(let on): on; case .chat(let chat): to?.chats.first { $0.id == chat }?.computer ?? "" }
        return to?.computers.first { $0.id == its }
    }

    func state(_ one: Thing) -> FileState {
        if let error = one.error { return .bad(error) }
        guard let bytes = one.bytes else { return .making }
        let takes = computer?.takes ?? Takes()
        return bytes > takes.each ? .bad(takes.tooLarge(one.name)) : .there
    }

    /// Why it can't be sent as it is
    var why: String? {
        for one in things { if case .bad(let why) = state(one) { return why } }
        let most = computer?.takes.count ?? 0
        return things.count > most ? W.tooMany(most) : failed
    }

    var canSend: Bool { sent == nil && !things.isEmpty && things.count <= computer?.takes.count ?? 0 && things.allSatisfy { state($0) == .there } }

    func send() {
        guard canSend, let handed, let to, let computer else { return }
        let chat: String? = if case .chat(let its) = goes { its } else { nil }
        do {
            try handed.send(Handed.Message(id: id, account: to.account, computer: computer.id, chat: chat, words: words.trimmingCharacters(in: .whitespacesAndNewlines), files: things.map(\.file)))
            sent = computer
            Self.wake(to.service)
        } catch { failed = (error as? CocoaError)?.code == .fileWriteOutOfSpace ? W.noSpace : W.notUp }
    }

    /// The sheet can't open the app. But when a request of its own is over and the sheet is gone, iOS starts the app behind the others (Send/Carrier.swift),
    /// so the smallest thing there is at the service is asked for, a little later. If that doesn't happen, it goes when the person opens the app
    private static func wake(_ service: URL) {
        guard Handed.group != nil else { return }
        let its = URLSessionConfiguration.background(withIdentifier: Handed.session)
        its.sharedContainerIdentifier = Handed.group
        its.httpShouldSetCookies = false
        let task = URLSession(configuration: its).downloadTask(with: service.appending(path: "healthz"))
        task.earliestBeginDate = .now + 5
        task.resume()
    }

    func cancel() { if sent == nil, let handed { try? FileManager.default.removeItem(at: handed.half(id)) } }
}
