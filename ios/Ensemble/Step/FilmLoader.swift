import AVFoundation
import Synchronization
import UniformTypeIdentifiers

/// Gives the player a film that lies on a computer: the player asks for the bytes it needs, wherever they are in it, and each piece comes from
/// `read` when it is asked for, one ahead (`Pieces`). So a film of 300 MB begins at once, and going to its middle costs no more than beginning it. A player's
/// request goes on until it has all of its bytes or the player drops it, which it does as soon as it has enough to go on.
nonisolated final class FilmLoader: NSObject, AVAssetResourceLoaderDelegate, Sendable {
    private let bytes: Int
    private let kind: String
    private let read: @Sendable (_ from: Int, _ to: Int) async throws -> Data
    private let queue = DispatchQueue(label: "film")
    private let reading = Mutex<[ObjectIdentifier: Task<Void, Never>]>([:])

    /// `read`: the bytes from the first up to the last, both included, or as many from the first as are there
    init(bytes: Int, kind: String, read: @escaping @Sendable (_ from: Int, _ to: Int) async throws -> Data) {
        (self.bytes, self.kind, self.read) = (bytes, kind, read)
    }

    /// The film for a player. It doesn't keep the loader, so whoever has the film does.
    func asset() -> AVURLAsset {
        let asset = AVURLAsset(url: URL(string: "ensemble-film://\(UUID().uuidString)/film")!)
        asset.resourceLoader.setDelegate(self, queue: queue)
        return asset
    }

    func end() {
        reading.withLock { all in
            all.values.forEach { $0.cancel() }
            all = [:]
        }
    }

    func resourceLoader(_ loader: AVAssetResourceLoader, shouldWaitForLoadingOfRequestedResource request: AVAssetResourceLoadingRequest) -> Bool {
        if let info = request.contentInformationRequest {
            info.contentType = (UTType(mimeType: kind) ?? .mpeg4Movie).identifier
            info.contentLength = Int64(bytes)
            info.isByteRangeAccessSupported = true
        }
        guard let data = request.dataRequest else {
            request.finishLoading()
            return true
        }
        let from = Int(data.requestedOffset)
        let to = data.requestsAllDataToEndOfResource ? bytes : min(bytes, from + data.requestedLength)
        let id = ObjectIdentifier(request)
        reading.withLock {
            $0[id] = Task { [read, weak self] in
                do {
                    try await Pieces.each(from, to, read) { request.dataRequest?.respond(with: $0) }
                    request.finishLoading()
                } catch is CancellationError {
                } catch {
                    request.finishLoading(with: error)
                }
                self?.reading.withLock { $0[id] = nil }
                withExtendedLifetime(request) {} // until here no other request can have its `id`
            }
        }
        return true
    }

    func resourceLoader(_ loader: AVAssetResourceLoader, didCancel request: AVAssetResourceLoadingRequest) {
        reading.withLock { $0.removeValue(forKey: ObjectIdentifier(request)) }?.cancel()
    }
}
