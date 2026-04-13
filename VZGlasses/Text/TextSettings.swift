import Foundation

/// User-controlled formatting for the markdown text shown on the glasses.
/// Persisted via AppStore. Mutations on the main thread.
public struct TextSettingsModel: Codable, Equatable {
    public var fontFamily: String
    public var fontSize: Int
    public var alignment: TextAlign
    public var wrapMode: WrapMode
    public var anchor: AnchorPoint
    public var color: InkColor
    public var lineSpacing: Int     // extra pixels between lines
    public var marginInsetX: Int    // pixels of inset from screen edges
    public var marginInsetY: Int

    public init(
        fontFamily: String = "HelveticaNeue",
        fontSize: Int = 28,
        alignment: TextAlign = .left,
        wrapMode: WrapMode = .wrap,
        anchor: AnchorPoint = .center,
        color: InkColor = .white,
        lineSpacing: Int = 4,
        marginInsetX: Int = 16,
        marginInsetY: Int = 16
    ) {
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.alignment = alignment
        self.wrapMode = wrapMode
        self.anchor = anchor
        self.color = color
        self.lineSpacing = lineSpacing
        self.marginInsetX = marginInsetX
        self.marginInsetY = marginInsetY
    }

    public static let `default` = TextSettingsModel()
}
