import Foundation
import AppKit
import CoreGraphics

/// Abstract surface for the Compositor. The real implementation drives the
/// Vuzix SDK's Canvas; a no-op fallback exists so the engine library compiles
/// (and unit tests run) without the SDK.
public protocol CanvasBackend: AnyObject {
    var isReady: Bool { get }
    func clearAll()
    func clearRect(_ rect: CGRect)
    func drawText(_ text: String, font: NSFont, color: CGColor, x: Int, y: Int, maxWidth: Int)
    func drawHollowRect(_ rect: CGRect, lineWidth: Int, color: CGColor)
    func commit()
}

public final class NoopCanvasBackend: CanvasBackend {
    public var isReady: Bool { false }
    public init() {}
    public func clearAll() {}
    public func clearRect(_ rect: CGRect) {}
    public func drawText(_ text: String, font: NSFont, color: CGColor, x: Int, y: Int, maxWidth: Int) {}
    public func drawHollowRect(_ rect: CGRect, lineWidth: Int, color: CGColor) {}
    public func commit() {}
}

#if canImport(UltraliteSDK)
import UltraliteSDK

/// Concrete backend driving an Ultralite.Canvas. Holds a *weak* reference to
/// the device so it stays in sync with the GlassesController's connection state.
public final class LiveCanvasBackend: CanvasBackend {
    public weak var device: Ultralite?

    public init(device: Ultralite? = nil) {
        self.device = device
    }

    public var isReady: Bool { device?.isConnected.value == true }

    private var canvas: UltraliteSDK.Canvas? { device?.canvas }

    public func clearAll() {
        canvas?.clearBackground()
    }

    public func clearRect(_ rect: CGRect) {
        canvas?.clearBackgroundRect(
            x: Int(rect.minX),
            y: Int(rect.minY),
            width: Int(rect.width),
            height: Int(rect.height)
        )
    }

    public func drawText(_ text: String, font: NSFont, color: CGColor, x: Int, y: Int, maxWidth: Int) {
        // We rasterize the glyphs into our own CGImage and ship it via
        // drawBackground(image:x:y:). This completely bypasses the SDK's
        // internal text-bitmap sizing (which tight-crops descenders on
        // `g`, `p`, `q`, `y`): we size the bitmap ourselves so a full
        // ascender + |descender| + leading + top/bottom safety pad always
        // fit inside the pixels the SDK receives.
        guard let canvas = canvas else { return }
        guard !text.isEmpty else { return }

        let topPad: CGFloat = 2
        let bottomPad: CGFloat = max(6, ceil(-font.descender) + 2)

        let nsColor = NSColor(cgColor: color) ?? NSColor.white
        let attr = NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: nsColor,
        ])

        // Measure wrapped rect with full font leading.
        let measured = attr.boundingRect(
            with: CGSize(width: CGFloat(max(1, maxWidth)), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        let bitmapWidth = max(1, min(Int(ceil(measured.width)) + 4, max(1, maxWidth)))
        let bitmapHeight = Int(ceil(measured.height + topPad + bottomPad))

        guard let ctx = CGContext(
            data: nil,
            width: bitmapWidth,
            height: bitmapHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue
                | CGImageAlphaInfo.premultipliedFirst.rawValue
        ) else { return }

        // Transparent surround — drawBackground only lights pixels with
        // non-zero alpha, so the rest of the frame stays intact.
        ctx.clear(CGRect(x: 0, y: 0, width: bitmapWidth, height: bitmapHeight))

        // Flip so NSAttributedString.draw treats (0,0) as top-left.
        ctx.translateBy(x: 0, y: CGFloat(bitmapHeight))
        ctx.scaleBy(x: 1, y: -1)

        let gCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = gCtx
        attr.draw(in: CGRect(
            x: 0,
            y: topPad,
            width: CGFloat(bitmapWidth),
            height: CGFloat(bitmapHeight) - topPad
        ))
        NSGraphicsContext.restoreGraphicsState()

        guard let image = ctx.makeImage() else { return }
        canvas.drawBackground(image: image, x: x, y: y)
    }

    public func drawHollowRect(_ rect: CGRect, lineWidth: Int, color: CGColor) {
        canvas?.drawRect(
            x: Int(rect.minX),
            y: Int(rect.minY),
            width: Int(rect.width),
            height: Int(rect.height),
            cornerRadius: 0,
            borderWidth: lineWidth,
            borderColor: color,
            fillColor: nil
        )
    }

    public func commit() {
        canvas?.commit()
    }
}
#endif
