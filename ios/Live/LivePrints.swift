import ImageIO
import SwiftUI

/// The app's pictures as an extension may have them: read at once, since nothing is waited for while a widget is drawn, and no larger than they are seen. iOS
/// shows no activity with a picture larger than its place, and gives a widget little memory.
nonisolated enum LivePrints {
    /// All of one of the app's own, for a square of so many points
    static func whole(_ name: String, _ points: CGFloat) -> Image? { file(name).flatMap { small($0, points) } }

    /// The paper's: 192 pixels stand for 160 points, as in the app
    static var grain: Image? { file("grain").flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }.map { Image(decorative: $0, scale: 1.2) } }

    /// Any picture, its longer side at most so many points
    static func small(_ picture: CGImageSource, _ points: CGFloat) -> Image? {
        let how: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                    kCGImageSourceThumbnailMaxPixelSize: points * 3]
        return CGImageSourceCreateThumbnailAtIndex(picture, 0, how as CFDictionary).map { Image(decorative: $0, scale: 3) }
    }

    /// Of a print that is `width` wide and begins at `left` and `top` of a room, what is seen in that room, and where
    static func seen(_ name: String, width: CGFloat, left: CGFloat, top: CGFloat, in room: CGSize) -> (picture: Image, at: CGRect)? {
        guard let its = file(name).flatMap({ CGImageSourceCreateImageAtIndex($0, 0, [kCGImageSourceShouldCache: false] as CFDictionary) }) else { return nil }
        let all = CGRect(x: left, y: top, width: width, height: width * CGFloat(its.height) / CGFloat(its.width))
        let at = all.intersection(CGRect(origin: .zero, size: room))
        // Clouds are soft: twice as many pixels as points are enough, and more than the print has are none
        let fine = min(2, CGFloat(its.width) / width), wide = Int((at.width * fine).rounded(.up)), high = Int((at.height * fine).rounded(.up))
        guard wide > 0, high > 0, let colours = CGColorSpace(name: CGColorSpace.sRGB), let ground = CGContext(
            data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: 0, space: colours, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // It counts from the bottom
        ground.draw(its, in: CGRect(x: (all.minX - at.minX) * fine, y: CGFloat(high) - (all.maxY - at.minY) * fine, width: all.width * fine, height: all.height * fine))
        return ground.makeImage().map { (Image(decorative: $0, scale: fine), at) }
    }

    private static func file(_ name: String) -> CGImageSource? {
        Bundle.main.url(forResource: name, withExtension: "png").flatMap { CGImageSourceCreateWithURL($0 as CFURL, nil) }
    }
}
