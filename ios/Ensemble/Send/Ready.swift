import AVFoundation
import ImageIO
import UniformTypeIdentifiers

/// A file as it leaves the phone. A photo is drawn anew, the right way up, from what is seen of it: so nothing goes along of where, when and by whom it was
/// taken, also not what the camera's maker hid in it, which the system's own filter leaves in (`kCGImageMetadataShouldExcludeGPS`). Everything else goes as
/// it is, without the place where its format has one; when that can't be taken out, the file doesn't go.
nonisolated enum Ready {
    nonisolated enum Look: String, Codable, Sendable { case picture, film, other }

    /// `file`: the one that was given, or a new one in the folder for it. `small`: a picture of it for this phone, as JPEG
    struct Made: Sendable {
        var file: URL
        var name: String
        var look = Look.other
        var seconds: Double?
        var small: Data?
    }

    /// Enough to look at it on this screen, in pixels
    private static let small = 1600
    /// An agent is shown a picture of so many bytes. A larger one it would have to open by itself
    private static let most = 10 << 20
    /// What cameras and pages write photos in. A picture of another kind is somebody's work
    private static let photos: Set<UTType> = [.jpeg, .heic, .heif, .png, .webP, UTType("public.avif") ?? .heif]

    /// `file` has its kind in its name's ending. `folder` is there, and empty. Throws `Refused`, with the words for the person
    @concurrent static func make(_ file: URL, into folder: URL) async throws -> Made {
        let name = file.lastPathComponent
        if let source = CGImageSourceCreateWithURL(file as CFURL, nil), CGImageSourceGetCount(source) > 0, let kind = CGImageSourceGetType(source).flatMap({ UTType($0 as String) }), kind.conforms(to: .image) {
            return try autoreleasepool { try picture(source, kind, file, name, folder) }
        }
        let film = AVURLAsset(url: file)
        return (try? await film.load(.isReadable)) == true ? try await take(film, file, name, folder) : Made(file: file, name: name)
    }

    // ---------- pictures ----------

    private static func picture(_ source: CGImageSource, _ kind: UTType, _ file: URL, _ name: String, _ folder: URL) throws -> Made {
        let main = CGImageSourceGetPrimaryImageIndex(source), its = properties(source, main)
        let small = drawn(source, main, small).flatMap { jpeg($0) }
        let moves = CGImageSourceGetCount(source) > 1 && (kind == .png || kind == .webP)
        guard photos.contains(kind) || kind.conforms(to: .rawImage), !moves else {
            return Made(file: try withoutPlace(source, kind, file, folder), name: name, look: .picture, small: small)
        }
        var side = max(its[kCGImagePropertyPixelWidth] as? Int ?? 0, its[kCGImagePropertyPixelHeight] as? Int ?? 0)
        // Drawings and what is seen through stay as sharp as they are
        let clear = its[kCGImagePropertyHasAlpha] as? Bool == true
        var png = kind == .png || clear
        while true {
            let ending = png ? "png" : "jpg", out = made(folder, ending)
            try autoreleasepool {
                guard side > 0, let image = drawn(source, main, side) else { throw Refused(code: "failed", words: W.cantRead) }
                guard let into = CGImageDestinationCreateWithURL(out as CFURL, (png ? UTType.png : .jpeg).identifier as CFString, 1, nil) else { throw Refused(code: "failed", words: W.cantRead) }
                CGImageDestinationAddImage(into, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
                guard CGImageDestinationFinalize(into) else { throw Refused(code: "failed", words: W.noSpace) }
            }
            // Asked of a new address each time, since one remembers what it was told
            if try made(folder, ending).resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0 <= most { return Made(file: out, name: renamed(name, ending), look: .picture, small: small) }
            if png, !clear { png = false } else { side = side * 4 / 5 }
        }
    }

    private static func properties(_ source: CGImageSource, _ at: Int) -> [CFString: Any] { CGImageSourceCopyPropertiesAtIndex(source, at, nil) as? [CFString: Any] ?? [:] }

    /// The right way up, `side` pixels at its longer side or as many as it has
    private static func drawn(_ source: CGImageSource, _ at: Int, _ side: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, at, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: side,
        ] as CFDictionary)
    }

    static func jpeg(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let into = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(into, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        return CGImageDestinationFinalize(into) ? data as Data : nil
    }

    /// As it is, when it doesn't say where. A TIFF that does is written anew without that: every page of it, each pixel as it was. What only changes the words
    /// about a picture (`CGImageDestinationCopyImageSource`) leaves the place in the file's bytes, and other kinds would lose their layers or stop moving.
    private static func withoutPlace(_ source: CGImageSource, _ kind: UTType, _ file: URL, _ folder: URL) throws -> URL {
        guard saysWhere(source) else { return file }
        let out = made(folder, file.pathExtension), count = CGImageSourceGetCount(source), stays = Refused(code: "failed", words: W.placeStays)
        guard kind == .tiff, let into = CGImageDestinationCreateWithURL(out as CFURL, kind.identifier as CFString, count, nil) else { throw stays }
        for page in 0..<count { CGImageDestinationAddImageFromSource(into, source, page, [kCGImagePropertyGPSDictionary: NSNull(), kCGImageMetadataShouldExcludeGPS: true] as CFDictionary) }
        guard CGImageDestinationFinalize(into) else { throw Refused(code: "failed", words: W.noSpace) }
        guard let now = CGImageSourceCreateWithURL(out as CFURL, nil), CGImageSourceGetCount(now) == count, !saysWhere(now) else { throw stays }
        return out
    }

    private static func saysWhere(_ source: CGImageSource) -> Bool { (0..<CGImageSourceGetCount(source)).contains { properties(source, $0)[kCGImagePropertyGPSDictionary] != nil } }

    // ---------- films and sound ----------

    /// When it can't be found out whether it says where it was taken it doesn't go either
    private static func take(_ film: AVURLAsset, _ file: URL, _ name: String, _ folder: URL) async throws -> Made {
        var made = Made(file: file, name: name)
        do {
            made.seconds = try? await film.load(.duration).seconds
            if try await !film.loadTracks(withMediaType: .video).isEmpty {
                made.look = .film
                let frames = AVAssetImageGenerator(asset: film)
                (frames.appliesPreferredTrackTransform, frames.maximumSize) = (true, CGSize(width: small, height: small))
                made.small = (try? await frames.image(at: .zero).image).flatMap(jpeg)
            }
            guard try await saysWhere(film) else { return made }
            let (out, ending) = try await bare(film, file, folder)
            guard try await !saysWhere(AVURLAsset(url: out)) else { throw Refused(code: "failed") }
            (made.file, made.name) = (out, ending == file.pathExtension.lowercased() ? name : renamed(name, ending))
            return made
        } catch is CancellationError { throw CancellationError() } catch {
            faults.error("where a film was taken stays in it: \(error)")
            throw Refused(code: "failed", words: W.placeStays)
        }
    }

    /// Whether it says where it was taken: once for all of it or one of its tracks, or second by second, as the cameras for sports do. A track of such notes
    /// that can't be read counts as one that does
    private static func saysWhere(_ film: AVAsset) async throws -> Bool {
        var notes = try await film.load(.metadata)
        for track in try await film.load(.tracks) {
            notes += try await track.load(.metadata)
            guard track.mediaType == .metadata else { continue }
            for its in try await track.load(.formatDescriptions) {
                guard let names = CMMetadataFormatDescriptionGetIdentifiers(its) as? [String], !names.contains(where: isPlace) else { return true }
            }
        }
        return notes.contains { $0.identifier.map { isPlace($0.rawValue) } ?? false }
    }

    private static func isPlace(_ name: String) -> Bool {
        name.lowercased().contains("location") || [AVMetadataIdentifier.quickTimeUserDataLocationISO6709, .identifier3GPUserDataLocation].contains { $0.rawValue == name }
    }

    /// The same pictures and the same sound in a new file, not computed anew, without the tracks of notes and what the system calls user-identifying
    private static func bare(_ film: AVAsset, _ file: URL, _ folder: URL) async throws -> (URL, ending: String) {
        let only = AVMutableComposition()
        for track in try await film.load(.tracks) where track.mediaType != .metadata {
            guard let its = only.addMutableTrack(withMediaType: track.mediaType, preferredTrackID: track.trackID) else { throw Refused(code: "failed") }
            let (range, turned) = try await track.load(.timeRange, .preferredTransform)
            try its.insertTimeRange(range, of: track, at: range.start)
            its.preferredTransform = turned
        }
        guard let session = AVAssetExportSession(asset: only, presetName: AVAssetExportPresetPassthrough) else { throw Refused(code: "failed") }
        session.metadataItemFilter = .forSharing()
        let own = UTType(filenameExtension: file.pathExtension).map { AVFileType($0.identifier) }, may = await session.compatibleFileTypes
        let kind = own.flatMap { may.contains($0) ? $0 : nil } ?? .mov, ending = kind == own ? file.pathExtension.lowercased() : "mov"
        let out = made(folder, ending)
        try await session.export(to: out, as: kind)
        return (out, ending)
    }

    // ---------- names ----------

    private static func made(_ folder: URL, _ ending: String) -> URL { folder.appending(path: "ready.\(ending)") }

    static func renamed(_ name: String, _ ending: String) -> String { "\((name as NSString).deletingPathExtension).\(ending)" }
}
