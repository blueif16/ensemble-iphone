import Foundation
import ImageIO

enum AccountPicture {
    /// At the largest size it is shown in, which is 88 points
    @concurrent nonisolated static func decode(_ data: Data) async -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let how: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: 264]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, how as CFDictionary)
    }
}
