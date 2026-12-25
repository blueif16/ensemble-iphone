import ImageIO
import SwiftUI

/// A picture of the computers', cut to the room it is given (`fills`) or whole in it: `Picture(chat: id, path: step.picture)`. Until it is there, and
/// if it can't be had, nothing is drawn and the ground of whoever shows it is seen. `says`: with its words then, "Only on Studio, …" while the
/// computer is off, "Picture" or `words` when it can't be shown. It comes by itself when the computer is back. `zoom`: how much larger than its room it
/// is looked at. What stands behind it hears how large the picture itself is, in its own pixels, or nothing when it can't be shown.
struct Picture: View {
    let chat: String
    let path: String?
    var size = Files.Size.small
    var fills = true
    var says = false
    var words: String?
    var zoom: CGFloat = 1
    var came: ((CGSize?) -> Void)?
    /// It is there, and is this file: its SHA-256, when it is the file itself (`size: .full`)
    var shows: ((String?) -> Void)?

    @Environment(Phone.self) private var phone
    @Environment(\.displayScale) private var scale
    @State private var room = Room.none
    @State private var shown: Shown?
    @State private var missing = false
    @State private var waits = false

    private struct Shown { let image: CGImage, of: Key }
    /// In pixels, in steps, so that a row that grows a little isn't decoded anew
    nonisolated struct Room: Hashable {
        static let none = Room(CGSize.zero)
        let width, height: Int
        init(_ size: CGSize) { (width, height) = (Int((size.width / 64).rounded(.up)) * 64, Int((size.height / 64).rounded(.up)) * 64) }
    }
    fileprivate struct Key: Hashable { let chat, path: String, size: Files.Size, room: Room, fills: Bool }
    private var key: Key? { path.flatMap { $0.isEmpty || room.width == 0 || room.height == 0 ? nil : Key(chat: chat, path: $0, size: size, room: room, fills: fills) } }

    var body: some View {
        ZStack {
            if let shown {
                Image(decorative: shown.image, scale: scale).resizable().aspectRatio(contentMode: fills ? .fill : .fit).transition(.opacity)
            } else if says, missing || waits {
                Text((waits ? phone.files.away(chat) : nil) ?? words ?? W.noPicture)
                    .type(.small).foregroundStyle(.ink3).multilineTextAlignment(.center).padding(Space.inside)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity).clipped()
        .onGeometryChange(for: Room.self) { [scale, zoom] in Room(CGSize(width: $0.size.width * scale * zoom, height: $0.size.height * scale * zoom)) } action: { room = $0 }
        .task(id: key) { await load() }
        .accessibilityLabel(words ?? W.noPicture)
    }

    private func load() async {
        guard let key else { return }
        if shown?.of.path != key.path || shown?.of.chat != key.chat { shown = nil }
        (missing, waits) = (false, false)
        while !Task.isCancelled {
            do {
                let image = try await Pictures.picture(key, phone.files)
                if Task.isCancelled { return }
                waits = false
                withAnimation(shown == nil ? .ease : nil) { shown = Shown(image: image.image, of: key) }
                came?(image.own)
                shows?(image.version)
                return
            } catch let e as Refused where e.code == "away" || e.code == "lost" {
                waits = true
                await phone.files.whenThere(key.chat, key.path)
                try? await Task.sleep(for: .milliseconds(300))   // one that breaks off again and again isn't asked for in one breath
            } catch {
                if Task.isCancelled { return }
                missing = true
                came?(nil)
                return
            }
        }
    }
}

/// The pictures that are decoded, at the size they were shown. The system takes them back when it needs the room.
private enum Pictures {
    nonisolated final class Held: Sendable {
        let image: CGImage
        /// How large the file's picture is
        let own: CGSize
        let version: String?
        init(_ image: CGImage, _ own: CGSize, _ version: String?) { (self.image, self.own, self.version) = (image, own, version) }
    }
    private static let held: NSCache<NSString, Held> = {
        let cache = NSCache<NSString, Held>()
        cache.totalCostLimit = 64 << 20
        return cache
    }()

    static func picture(_ key: Picture.Key, _ files: Files) async throws -> Held {
        let name = "\(key.chat)|\(key.path)|\(key.size)|\(key.room.width)x\(key.room.height)|\(key.fills)" as NSString
        if let had = held.object(forKey: name) { return had }
        let its = try await decode(try await files.picture(key.chat, key.path, key.size), key.room, fills: key.fills)
        held.setObject(its, forKey: name, cost: its.image.bytesPerRow * its.image.height)
        return its
    }

    // Only as many pixels as are seen
    @concurrent nonisolated private static func decode(_ its: Files.Got, _ room: Picture.Room, fills: Bool) async throws -> Held {
        guard let source = CGImageSourceCreateWithData(its.bytes as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let about = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any], var width = about[kCGImagePropertyPixelWidth] as? CGFloat, var height = about[kCGImagePropertyPixelHeight] as? CGFloat,
              width > 0, height > 0 else { throw Refused(code: "failed") }
        // From the fifth on it lies on its side in the file
        if let turned = about[kCGImagePropertyOrientation] as? Int, turned > 4 { swap(&width, &height) }
        let (wide, high) = (CGFloat(room.width) / width, CGFloat(room.height) / height)
        let most = max(width, height) * min(1, fills ? max(wide, high) : min(wide, high))
        let how: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                    kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: Int(most.rounded(.up))]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, how as CFDictionary) else { throw Refused(code: "failed") }
        return Held(image, CGSize(width: width, height: height), its.version)
    }
}

/// A picture of something that was made, on a page: round at its corners, a film with its play button and its length, and under it the words about it:
/// `FramedPicture(chat: id, path: path, film: true, seconds: 12, words: "Draft 2")`
struct FramedPicture: View {
    let chat: String
    let path: String?
    var film = false
    var seconds: Double?
    var words: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.wash.aspectRatio(16 / 9, contentMode: .fit).overlay { Picture(chat: chat, path: path) }
                .clipShape(.rect(cornerRadius: Radius.picture, style: .continuous))
                .overlay(alignment: .bottomLeading) { if film { Length(seconds: seconds).padding(Space.beside) } }
            if let words, !words.isEmpty { Text(words).type(.small).foregroundStyle(.ink2) }
        }
    }
}

/// That it is a film, and how long, in the corner of its picture
struct Length: View {
    let seconds: Double?
    var body: some View {
        HStack(spacing: 4) {
            FixedIcon(.play, 20)
            if let seconds, seconds > 0 { Text(W.clock(seconds, tenths: false)).type(.strong).monospacedDigit() }
        }
        .foregroundStyle(.ink).padding(.leading, 10).padding(.trailing, seconds == nil ? 10 : 14).frame(minHeight: 40).floats()
        .accessibilityElement(children: .combine)
    }
}
