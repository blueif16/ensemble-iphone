import ImageIO
import QuickLook
import SwiftUI

/// The photos and files of a message that isn't sent yet, in a row, and under them why the message can't go with them
struct ChosenFiles: View {
    /// Whose they are, as in `Parcels`
    let draft: String
    let computer: Computer
    var large = false
    @Environment(Phone.self) private var phone
    @State private var looks: URL?
    @State private var signsIn = false

    var body: some View {
        let all = phone.parcels, its = all.of(draft), bad = its.first { $0.error != nil }, why = all.objects(draft, for: computer), beside: CGFloat = large ? Space.edge : 4
        if !its.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ScrollViewReader { row in
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(its) { p in
                                ParcelTile(parcel: p, large: large) { looks = all.picture(of: p) } takeOut: { all.remove(p.id, from: draft) }
                            }
                        }
                        .padding(.horizontal, beside)
                    }
                    .scrollIndicators(.hidden).scrolledByHand()
                    .onChange(of: bad?.id) { if let bad { withAnimation(.ease) { row.scrollTo(bad.id) } } }
                }
                if let why {
                    HStack(spacing: Space.beside) {
                        Text(why).type(.small).foregroundStyle(.fail)
                        if bad?.error?.code == "nobody" { Button(A.signIn) { signsIn = true }.buttonStyle(LinkButton(small: true)) }
                    }
                    .padding(.horizontal, beside)
                } else if all.isUsedUp { Text(W.usedUp).type(.small).foregroundStyle(.ink2).padding(.horizontal, beside) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .sensoryFeedback(.error, trigger: why) { $1 != nil }
            .onChange(of: why) { if let why { AccessibilityNotification.Announcement(why).post() } }
            .quickLookPreview($looks, in: its.compactMap { all.picture(of: $0) })
            .sheet(isPresented: $signsIn, onDismiss: all.go) { SignInSheet() }
        }
    }
}

/// A picture of this phone's own, not larger than it is needed
@concurrent nonisolated private func read(_ file: URL?, _ pixels: Int) async -> CGImage? {
    guard let file, let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
    return CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: pixels] as CFDictionary)
}

private struct ParcelTile: View {
    let parcel: Parcel
    let large: Bool
    let open, takeOut: () -> Void
    @Environment(Phone.self) private var phone
    @State private var image: CGImage?

    var body: some View {
        FileTile(image: image, name: parcel.name, isSeen: parcel.look != .other, bytes: parcel.bytes, seconds: parcel.seconds, state: phone.parcels.state(parcel), large: large,
                 open: image == nil ? nil : open, takeOut: takeOut)
            // Twice as large as the square, since a wide one is cut to it
            .task(id: parcel.seen) { image = await read(phone.parcels.picture(of: parcel), large ? 600 : 450) }
    }
}

/// Those of a message that waits to go out, over its words, as they stand in the chat once it has arrived
struct SentFiles: View {
    let ids: [String]
    @Environment(Phone.self) private var phone
    @State private var looks: URL?

    var body: some View {
        let all = phone.parcels, its = ids.compactMap { all.all[$0] }, seen = its.filter { $0.look != .other }
        VStack(alignment: .trailing, spacing: 8) {
            if seen.count == 1 { one(seen[0], alone: true) } else if !seen.isEmpty { SentSquares(count: seen.count) { one(seen[$0], alone: false) } }
            ForEach(its.filter { $0.look == .other }) { p in ToTheRight { Bubble(words: p.name.isEmpty ? W.aFile : p.name, icon: .page) } }
        }
        .quickLookPreview($looks, in: seen.compactMap { all.picture(of: $0) })
    }

    private func one(_ p: Parcel, alone: Bool) -> some View { SentPicture(parcel: p, alone: alone) { looks = phone.parcels.picture(of: p) } }
}

/// One picture of them: alone in its own shape, else a square
private struct SentPicture: View {
    let parcel: Parcel
    let alone: Bool
    let open: () -> Void
    @Environment(Phone.self) private var phone
    @Environment(\.highest) private var highest
    @State private var image: CGImage?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: alone ? Radius.picture : Radius.cell, style: .continuous)
        let ratio = alone ? image.map { CGFloat($0.width) / CGFloat(max($0.height, 1)) } ?? 4 / 3 : 1
        Button(action: open) {
            InShape(ratio: ratio, most: highest, widest: alone ? 200 : 132) {
                Color.wash.overlay { if let image { Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fill) } }
                    .overlay(alignment: .bottomLeading) { if let seconds = parcel.seconds { FilmLength(seconds: seconds).padding(.leading, 6).padding(.bottom, 5) } }
            }
            .clipShape(shape).overlay { shape.strokeBorder(.edge, lineWidth: 1) }
        }
        .buttonStyle(CardButton()).accessibilityLabel(parcel.seconds.map(W.filmOf) ?? W.noPicture)
        .task(id: parcel.seen) { image = await read(phone.parcels.picture(of: parcel), 900) }
    }
}
