import SwiftUI
import Testing
import UIKit

/// In-house screen checks: render a view off-screen with `ImageRenderer` and assert properties
/// (renders, not blank, no horizontal overflow, bounded height, light differs from dark).
/// See docs/screen-checks.md. Test target only.
@MainActor
enum ScreenCheck {
    struct Variant: Sendable {
        let name: String
        let colorScheme: ColorScheme
        let dynamicTypeSize: DynamicTypeSize
    }

    static let standard: [Variant] = [
        Variant(name: "light-large", colorScheme: .light, dynamicTypeSize: .large),
        Variant(name: "dark-large", colorScheme: .dark, dynamicTypeSize: .large),
        Variant(name: "light-accessibility5", colorScheme: .light, dynamicTypeSize: .accessibility5),
        Variant(name: "dark-accessibility5", colorScheme: .dark, dynamicTypeSize: .accessibility5),
    ]

    static let defaultWidth: CGFloat = 393

    struct Rendered {
        let image: CGImage?
        /// Size in points.
        let size: CGSize
    }

    static func render<V: View>(_ view: V, width: CGFloat = defaultWidth, variant: Variant) -> Rendered {
        let content = view
            .environment(\.colorScheme, variant.colorScheme)
            .dynamicTypeSize(variant.dynamicTypeSize)
        let renderer = ImageRenderer(content: content)
        renderer.proposedSize = ProposedViewSize(width: width, height: nil)
        renderer.scale = 3
        guard let image = renderer.cgImage else { return Rendered(image: nil, size: .zero) }
        return Rendered(image: image, size: CGSize(width: CGFloat(image.width) / 3, height: CGFloat(image.height) / 3))
    }

    /// Every problem found across the variants; empty means the view passes.
    static func problems<V: View>(
        name: String,
        width: CGFloat = defaultWidth,
        maxHeight: CGFloat? = nil,
        variants: [Variant] = standard,
        view: V
    ) -> [String] {
        var found: [String] = []
        var lightData: [String: Data] = [:]
        var darkData: [String: Data] = [:]
        for variant in variants {
            let label = "\(name) [\(variant.name)]"
            let rendered = render(view, width: width, variant: variant)
            guard let image = rendered.image else {
                found.append("\(label): no image")
                continue
            }
            if rendered.size.width <= 0 || rendered.size.height <= 0 {
                found.append("\(label): zero size")
                continue
            }
            if let png = pngData(image) {
                Attachment.record(png, named: "\(label).png")
            }
            if isBlank(image) {
                found.append("\(label): blank")
            } else if isSingleColour(image) {
                found.append("\(label): single colour (only the background was drawn)")
            }
            if rendered.size.width > width + 0.5 {
                found.append("\(label): overflow (\(rendered.size.width) > \(width))")
            }
            if let maxHeight, rendered.size.height > maxHeight {
                found.append("\(label): too tall (\(rendered.size.height) > \(maxHeight))")
            }
            let key = "\(variant.dynamicTypeSize)"
            if let data = pixelData(image) {
                if variant.colorScheme == .light { lightData[key] = data } else { darkData[key] = data }
            }
        }
        for (key, light) in lightData {
            if let dark = darkData[key], light == dark {
                found.append("\(name) [\(key)]: light and dark renders are identical")
            }
        }
        return found
    }

    private static func pngData(_ image: CGImage) -> Data? {
        UIImage(cgImage: image).pngData()
    }

    private static func pixels(_ image: CGImage) -> (data: [UInt8], count: Int)? {
        let width = image.width, height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let drew = data.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(
                data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drew ? (data, width * height) : nil
    }

    /// True when fewer than 0.5 % of the pixels are visible.
    private static func isBlank(_ image: CGImage) -> Bool {
        guard let (data, count) = pixels(image), count > 0 else { return true }
        var opaque = 0
        for index in stride(from: 3, to: data.count, by: 4) where data[index] > 12 { opaque += 1 }
        return opaque * 200 < count
    }

    /// True when fewer than 0.2 % of the pixels differ from the top-left corner pixel (a render of only the background).
    static func isSingleColour(_ image: CGImage) -> Bool {
        guard let (data, count) = pixels(image), count > 0 else { return true }
        let corner = Array(data[0..<4])
        var differing = 0
        for index in stride(from: 0, to: data.count, by: 4) {
            let delta = abs(Int(data[index]) - Int(corner[0])) + abs(Int(data[index + 1]) - Int(corner[1]))
                + abs(Int(data[index + 2]) - Int(corner[2])) + abs(Int(data[index + 3]) - Int(corner[3]))
            if delta > 24 { differing += 1 }
        }
        return differing * 500 < count
    }

    private static func pixelData(_ image: CGImage) -> Data? {
        pixels(image).map { Data($0.data) }
    }
}
