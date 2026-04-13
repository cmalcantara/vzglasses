import Foundation
import Combine

/// Single 1Hz heartbeat that advances every running timer in lockstep with the
/// Mac clock, decides visibility per the overlay/popup rules, and pushes the
/// resulting overlays into the Compositor.
public final class TimerEngine: ObservableObject {
    public let library: TimerLibrary
    public weak var compositor: Compositor?
    public let logger: Logger

    private var heartbeat: Timer?
    private var bag = Set<AnyCancellable>()

    public init(library: TimerLibrary, logger: Logger = .shared) {
        self.library = library
        self.logger = logger
    }

    public func start() {
        stop()
        // Align to next whole second so all visible counts tick together.
        let now = Date()
        let frac = now.timeIntervalSince1970 - floor(now.timeIntervalSince1970)
        let initialDelay = max(0, 1.0 - frac)
        DispatchQueue.main.asyncAfter(deadline: .now() + initialDelay) { [weak self] in
            guard let self = self else { return }
            self.heartbeat = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                self?.tick()
            }
            RunLoop.main.add(self.heartbeat!, forMode: .common)
            self.tick()
        }
    }

    public func stop() {
        heartbeat?.invalidate()
        heartbeat = nil
    }

    // MARK: Per-timer control

    public func startTimer(_ id: UUID) {
        guard let rt = library.find(id) else { return }
        rt.reset()
        rt.startedAt = Date()
        rt.state = .running
        rt.visibleOnGlasses = true
        logger.info("Timer", "Start \(rt.config.name) (\(rt.config.durationSeconds)s)")
        pushOverlays()
    }

    public func stopTimer(_ id: UUID) {
        guard let rt = library.find(id) else { return }
        rt.state = .stopped
        rt.visibleOnGlasses = false
        rt.reset()
        logger.info("Timer", "Stop \(rt.config.name)")
        pushOverlays()
    }

    public func pauseTimer(_ id: UUID) {
        guard let rt = library.find(id), rt.state == .running else { return }
        rt.state = .paused
        rt.startedAt = nil
        logger.info("Timer", "Pause \(rt.config.name) at \(rt.remaining)s")
        pushOverlays()
    }

    public func resumeTimer(_ id: UUID) {
        guard let rt = library.find(id), rt.state == .paused else { return }
        let elapsedBefore = rt.config.durationSeconds - rt.remaining
        rt.startedAt = Date().addingTimeInterval(-TimeInterval(elapsedBefore))
        rt.state = .running
        rt.visibleOnGlasses = true
        logger.info("Timer", "Resume \(rt.config.name) from \(rt.remaining)s")
        pushOverlays()
    }

    public func resetTimer(_ id: UUID) {
        guard let rt = library.find(id) else { return }
        rt.state = .stopped
        rt.visibleOnGlasses = false
        rt.reset()
        logger.info("Timer", "Reset \(rt.config.name)")
        pushOverlays()
    }

    public func showPreview(_ id: UUID) {
        guard let rt = library.find(id) else { return }
        rt.reset()
        rt.state = .preview
        rt.visibleOnGlasses = true
        pushOverlays()
    }
    public func hidePreview(_ id: UUID) {
        guard let rt = library.find(id) else { return }
        if rt.state == .preview {
            rt.state = .stopped
            rt.visibleOnGlasses = false
            rt.reset()
            pushOverlays()
        }
    }

    // MARK: Tick

    private func tick() {
        let now = Date()
        var changed = false
        for rt in library.runtimes {
            switch rt.state {
            case .running:
                if updateRunning(rt, now: now) { changed = true }
            case .preview, .stopped, .paused:
                continue
            }
        }
        if changed { pushOverlays() }
    }

    /// Returns true if anything visible/render-affecting changed.
    private func updateRunning(_ rt: TimerRuntime, now: Date) -> Bool {
        guard let started = rt.startedAt else { return false }
        let elapsed = Int(now.timeIntervalSince(started))
        let newRemaining = max(0, rt.config.durationSeconds - elapsed)
        let prevRemaining = rt.remaining
        rt.remaining = newRemaining

        // Auto-stop when finished.
        if newRemaining == 0 && prevRemaining > 0 {
            rt.visibleOnGlasses = true
            rt.popupVisibleUntil = now.addingTimeInterval(5)
            logger.info("Timer", "\(rt.config.name) finished")
        }

        // Evaluate popup triggers.
        for (idx, pop) in rt.config.popups.enumerated() {
            switch pop.kind {
            case .oneShot:
                if newRemaining == pop.interval && !rt.firedOneShots.contains(idx) {
                    rt.firedOneShots.insert(idx)
                    rt.popupVisibleUntil = now.addingTimeInterval(TimeInterval(pop.duration))
                    logger.info("Timer", "Popup oneShot @\(pop.interval)s for \(rt.config.name)")
                }
            case .recurring:
                if pop.interval > 0
                    && elapsed > 0
                    && elapsed % pop.interval == 0
                    && rt.lastRecurringFire[idx] != elapsed {
                    rt.lastRecurringFire[idx] = elapsed
                    rt.popupVisibleUntil = now.addingTimeInterval(TimeInterval(pop.duration))
                    logger.info("Timer", "Popup recurring (every \(pop.interval)s) for \(rt.config.name)")
                }
            }
        }

        // Decide visibility.
        let inStartOverlay = elapsed < rt.config.startOverlaySeconds
        let inPopup = (rt.popupVisibleUntil.map { now < $0 } ?? false)
        let shouldShow = inStartOverlay || inPopup

        let visibilityChanged = (shouldShow != rt.visibleOnGlasses)
        rt.visibleOnGlasses = shouldShow
        let valueChanged = (newRemaining != prevRemaining) && shouldShow
        return visibilityChanged || valueChanged
    }

    // MARK: Overlay push

    public func pushOverlays() {
        guard let comp = compositor else { return }
        let overlays = library.runtimes.map { $0.overlay }
        comp.update { state in
            state.timers = overlays
        }
    }
}
