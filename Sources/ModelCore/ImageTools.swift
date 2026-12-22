import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ImageTools {
    public static func png(_ image: CGImage) -> Data? {
        let d = NSMutableData()
        guard let w = CGImageDestinationCreateWithData(d, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(w, image, nil)
        return CGImageDestinationFinalize(w) ? d as Data : nil
    }

    public static func write(_ image: CGImage, to url: URL) throws {
        guard let d = png(image) else { throw CocoaError(.fileWriteUnknown) }
        try d.write(to: url, options: .atomic)
    }

    public static func read(_ url: URL) -> CGImage? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }

    /// Picture from raw RGBA bytes (sRGB, straight alpha).
    public static func image(rgba: Data, width: Int, height: Int, alpha: Bool) -> CGImage? {
        guard let p = CGDataProvider(data: rgba as CFData) else { return nil }
        let info = CGBitmapInfo(rawValue: (alpha ? CGImageAlphaInfo.last : .noneSkipLast).rawValue)
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info, provider: p, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
