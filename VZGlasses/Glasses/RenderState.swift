import Foundation
import CoreGraphics

/// Snapshot of everything that *should* appear on the glasses display.
/// Renderer turns this into Canvas operations. Mutated by subsystems on main.
public struct RenderState: Equatable {
    public var border: BorderState
    public var markdown: MarkdownState
    public var timers: [TimerOverlay]

    public init(
        border: BorderState = .init(),
        markdown: MarkdownState = .init(),
        timers: [TimerOverlay] = []
    ) {
        self.border = border
        self.markdown = markdown
        self.timers = timers
    }
}

public struct BorderState: Equatable {
    public var visible: Bool = false
    public var thickness: Int = 4
    public var color: InkColor = .white
    public var inset: Int = 2
    public init() {}
}

public struct MarkdownState: Equatable {
    public var visible: Bool = false
    public var lines: [String] = []
    public var settings: TextSettingsModel = .default
    public init() {}
}

/// One countdown timer's screen-side state. Bound to a TimerConfig by `configID`.
public struct TimerOverlay: Equatable, Identifiable {
    public var id: UUID { configID }
    public var configID: UUID
    public var label: String           // text actually drawn (e.g. "Lunch  3:21")
    public var visible: Bool
    public var anchor: AnchorPoint
    public var fontFamily: String
    public var fontSize: Int
    public var color: InkColor

    public init(
        configID: UUID,
        label: String,
        visible: Bool,
        anchor: AnchorPoint,
        fontFamily: String,
        fontSize: Int,
        color: InkColor
    ) {
        self.configID = configID
        self.label = label
        self.visible = visible
        self.anchor = anchor
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.color = color
    }
}
