import Foundation
import CoreGraphics

/// Vuzix Z100 panel constants and shared geometry types.
public enum Display {
    public static let width: Int = 640
    public static let height: Int = 480
    public static let bounds = CGRect(x: 0, y: 0, width: width, height: height)
}

/// 9-point anchor matching Ultralite.Canvas.Anchor.
public enum AnchorPoint: String, Codable, CaseIterable {
    case topLeft, topCenter, topRight
    case midLeft, center, midRight
    case bottomLeft, bottomCenter, bottomRight

    public var display: String {
        switch self {
        case .topLeft: return "Top Left"
        case .topCenter: return "Top Center"
        case .topRight: return "Top Right"
        case .midLeft: return "Mid Left"
        case .center: return "Center"
        case .midRight: return "Mid Right"
        case .bottomLeft: return "Bottom Left"
        case .bottomCenter: return "Bottom Center"
        case .bottomRight: return "Bottom Right"
        }
    }

    /// Place a content rect of `size` inside `container` according to this anchor,
    /// with optional pixel offset (offset is applied after anchoring).
    public func place(size: CGSize, in container: CGRect, offset: CGPoint = .zero) -> CGRect {
        let x: CGFloat
        let y: CGFloat
        switch self {
        case .topLeft, .midLeft, .bottomLeft:
            x = container.minX
        case .topCenter, .center, .bottomCenter:
            x = container.midX - size.width / 2
        case .topRight, .midRight, .bottomRight:
            x = container.maxX - size.width
        }
        switch self {
        case .topLeft, .topCenter, .topRight:
            y = container.minY
        case .midLeft, .center, .midRight:
            y = container.midY - size.height / 2
        case .bottomLeft, .bottomCenter, .bottomRight:
            y = container.maxY - size.height
        }
        return CGRect(x: x + offset.x, y: y + offset.y, width: size.width, height: size.height)
    }
}

public enum TextAlign: String, Codable, CaseIterable {
    case left, center, right
    public var display: String { rawValue.capitalized }
}

public enum WrapMode: String, Codable, CaseIterable {
    case wrap, truncate, clip
    public var display: String { rawValue.capitalized }
}

public enum InkColor: String, Codable, CaseIterable {
    case white, dim, mid, black
    public var display: String { rawValue.capitalized }
    public var cgGray: CGFloat {
        switch self {
        case .white: return 1.0
        case .dim:   return 0.66
        case .mid:   return 0.33
        case .black: return 0.0
        }
    }
    public var cgColor: CGColor { CGColor(gray: cgGray, alpha: 1.0) }
}
