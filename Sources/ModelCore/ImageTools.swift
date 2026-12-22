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

    /// Raw 8-bit RGBA values of a picture, stretched to a size and not color-managed: for maps that hold numbers.
    public static func numbers(_ i: CGImage, _ w: Int, _ h: Int) -> [UInt8]? {
        let raw = i.colorSpace?.model == .rgb ? i.copy(colorSpace: CGColorSpaceCreateDeviceRGB()) ?? i : i.colorSpace?.model == .monochrome ? i.copy(colorSpace: CGColorSpaceCreateDeviceGray()) ?? i : i
        var d = [UInt8](repeating: 0, count: w * h * 4)
        return d.withUnsafeMutableBytes { b in
            guard let c = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            c.interpolationQuality = .high; c.draw(raw, in: CGRect(x: 0, y: 0, width: w, height: h)); return true
        } ? d : nil
    }

    /// One map with roughness in green and metal in blue, the way glTF has it, from two that come apart. A missing one reads as 1.
    static func roughMetal(rough: CGImage?, metal: CGImage?) -> Data? {
        let w = max(rough?.width ?? 1, metal?.width ?? 1), h = max(rough?.height ?? 1, metal?.height ?? 1)
        var o = Data(repeating: 255, count: w * h * 4)
        if let r = rough { guard let n = numbers(r, w, h) else { return nil }; for i in stride(from: 1, to: n.count, by: 4) { o[i] = n[i] } }
        if let m = metal { guard let n = numbers(m, w, h) else { return nil }; for i in stride(from: 2, to: n.count, by: 4) { o[i] = n[i] } }
        return image(rgba: o, width: w, height: h, alpha: false).flatMap(png)
    }

    /// Picture from raw RGBA bytes (sRGB, straight alpha).
    public static func image(rgba: Data, width: Int, height: Int, alpha: Bool) -> CGImage? {
        guard let p = CGDataProvider(data: rgba as CFData) else { return nil }
        let info = CGBitmapInfo(rawValue: (alpha ? CGImageAlphaInfo.last : .noneSkipLast).rawValue)
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info, provider: p, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
