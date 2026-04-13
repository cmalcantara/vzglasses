import Foundation

public struct PopupSchedule: Codable, Equatable {
    public enum Kind: String, Codable, CaseIterable {
        case oneShot   // fires once at `at` (seconds remaining)
        case recurring // fires every `interval` seconds
    }
    public var kind: Kind
    /// For oneShot: seconds remaining when popup fires.
    /// For recurring: interval in seconds.
    public var interval: Int
    /// How long the popup stays visible (seconds).
    public var duration: Int

    public init(kind: Kind = .recurring, interval: Int = 60, duration: Int = 3) {
        self.kind = kind
        self.interval = interval
        self.duration = duration
    }
}

public struct TimerConfig: Codable, Identifiable, Equatable {
    public var id: UUID
    public var name: String
    public var showName: Bool
    /// Total countdown duration in seconds.
    public var durationSeconds: Int
    public var anchor: AnchorPoint
    public var fontFamily: String
    public var fontSize: Int
    public var color: InkColor
    /// How many seconds at the start of the countdown the timer is held visible
    /// before auto-hiding until a popup fires. (2 / 5 / 10 from the spec.)
    public var startOverlaySeconds: Int
    public var popups: [PopupSchedule]

    public init(
        id: UUID = UUID(),
        name: String = "New Timer",
        showName: Bool = true,
        durationSeconds: Int = 600,
        anchor: AnchorPoint = .topRight,
        fontFamily: String = "HelveticaNeue-Bold",
        fontSize: Int = 36,
        color: InkColor = .white,
        startOverlaySeconds: Int = 5,
        popups: [PopupSchedule] = []
    ) {
        self.id = id
        self.name = name
        self.showName = showName
        self.durationSeconds = durationSeconds
        self.anchor = anchor
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.color = color
        self.startOverlaySeconds = startOverlaySeconds
        self.popups = popups
    }

    public static func formatRemaining(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600
        let m = (s % 3600) / 60
        let sec = s % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, sec)
        } else {
            return String(format: "%d:%02d", m, sec)
        }
    }
}
