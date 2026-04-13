import Foundation
import Combine

/// Per-timer runtime state. Lives inside TimerLibrary; ticked by TimerEngine.
public final class TimerRuntime: ObservableObject, Identifiable {
    public enum State: Equatable {
        case stopped
        case running
        case paused
        case preview
    }

    public var id: UUID { config.id }

    @Published public var config: TimerConfig
    @Published public var state: State = .stopped
    @Published public var remaining: Int
    @Published public var visibleOnGlasses: Bool = false

    public var startedAt: Date?
    public var popupVisibleUntil: Date?
    public var firedOneShots: Set<Int> = []
    public var lastRecurringFire: [Int: Int] = [:]  // popup index -> elapsedAtFire

    public init(config: TimerConfig) {
        self.config = config
        self.remaining = config.durationSeconds
    }

    public func reset() {
        remaining = config.durationSeconds
        startedAt = nil
        popupVisibleUntil = nil
        firedOneShots.removeAll()
        lastRecurringFire.removeAll()
        visibleOnGlasses = false
    }

    public var displayLabel: String {
        let timeStr = TimerConfig.formatRemaining(remaining)
        if config.showName {
            return "\(config.name)  \(timeStr)"
        } else {
            return timeStr
        }
    }

    public var overlay: TimerOverlay {
        TimerOverlay(
            configID: config.id,
            label: displayLabel,
            visible: visibleOnGlasses,
            anchor: config.anchor,
            fontFamily: config.fontFamily,
            fontSize: config.fontSize,
            color: config.color
        )
    }
}
