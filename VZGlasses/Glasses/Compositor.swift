import Foundation
import Combine
import AppKit

/// Single owner of canvas writes. Subsystems mutate `state` (any thread) and call
/// `markDirty()`; the compositor coalesces commits at up to 15 Hz.
///
/// Architecture: there is exactly one `Compositor` per app. It owns a `RenderState`,
/// the `CanvasBackend`, the last-rendered regions, and the dirty flag. All canvas
/// mutation goes through here. Subsystems never touch the SDK.
public final class Compositor: ObservableObject {

    @Published public private(set) var lastResult: RenderResult = RenderResult(
        ops: [], regions: RenderRegions(), warnings: []
    )
    @Published public private(set) var lastRenderedAt: Date? = nil
    @Published public var enabled: Bool = false {
        didSet { if enabled { markDirty() } }
    }

    public var backend: CanvasBackend
    public let logger: Logger

    private let lock = NSLock()
    private var _state = RenderState()
    private var dirty = false
    private let coalesceInterval: TimeInterval = 1.0 / 15.0
    private var lastCommitAt: Date = .distantPast
    private var pendingTimer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "vzglasses.compositor", qos: .userInitiated)

    public init(backend: CanvasBackend, logger: Logger = .shared) {
        self.backend = backend
        self.logger = logger
    }

    // MARK: State mutators (any thread)

    public func update(_ block: (inout RenderState) -> Void) {
        lock.lock()
        block(&_state)
        lock.unlock()
        markDirty()
    }

    public func snapshot() -> RenderState {
        lock.lock(); defer { lock.unlock() }
        return _state
    }

    public func markDirty() {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.dirty = true
            self.scheduleFlush()
        }
    }

    private func scheduleFlush() {
        let now = Date()
        let elapsed = now.timeIntervalSince(lastCommitAt)
        if elapsed >= coalesceInterval {
            flush()
        } else {
            // Coalesce: schedule one flush at the next slot
            if pendingTimer == nil {
                let t = DispatchSource.makeTimerSource(queue: queue)
                t.schedule(deadline: .now() + (coalesceInterval - elapsed))
                t.setEventHandler { [weak self] in
                    self?.pendingTimer = nil
                    self?.flush()
                }
                t.resume()
                pendingTimer = t
            }
        }
    }

    private func flush() {
        guard enabled else { return }
        guard backend.isReady else { return }
        guard dirty else { return }
        dirty = false
        lastCommitAt = Date()

        let snap = snapshot()
        let result = BackgroundRenderer.render(snap)

        for op in result.ops {
            apply(op)
        }
        backend.commit()

        for w in result.warnings {
            logger.warn("Compositor", w)
        }

        DispatchQueue.main.async { [weak self] in
            self?.lastResult = result
            self?.lastRenderedAt = Date()
        }
    }

    private func apply(_ op: DrawOp) {
        switch op.kind {
        case .clearAll:
            backend.clearAll()
        case .clearRect(let r):
            backend.clearRect(r)
        case .drawText(let text, let family, let size, let color, let rect):
            let font = BackgroundRenderer.resolveFont(family: family, size: size)
            backend.drawText(
                text,
                font: font,
                color: color.cgColor,
                x: Int(rect.minX),
                y: Int(rect.minY),
                maxWidth: Int(rect.width)
            )
        case .drawHollowRect(let r, let lw, let color):
            backend.drawHollowRect(r, lineWidth: lw, color: color.cgColor)
        }
    }

    /// Force a fresh render (e.g. after reconnect). The next `flush()` will run
    /// even if the model hasn't changed.
    public func rerender() {
        markDirty()
    }
}
