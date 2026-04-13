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
        _ = canvas?.drawStaticText(text: text, font: font, color: color, x: x, y: y, maxWidth: maxWidth)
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
