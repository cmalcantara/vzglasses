import Foundation
import Combine
import SwiftUI

/// Top-level model wired into ContentView. Owns all engine objects and the
/// command router. Created once in `VZGlassesApp` and injected via @StateObject.
public final class AppViewModel: ObservableObject {
    public let glasses: GlassesController
    public let markdown: MarkdownLibrary
    public let timers: TimerLibrary
    public let timerEngine: TimerEngine
    public let router: CommandRouter
    public let textSettings: TextSettingsStore
    public let battery: BatteryMonitor
    public let logger = Logger.shared
    public let budget = BudgetTracker.shared

    private var bag: Set<AnyCancellable> = []

    public init() {
        let bm = BatteryMonitor()
        let g = GlassesController(batteryMonitor: bm)
        let md = MarkdownLibrary()
        let tl = TimerLibrary()
        let te = TimerEngine(library: tl)
        let ts = TextSettingsStore()
        let rt = CommandRouter(glasses: g, markdown: md, timers: tl, engine: te)

        self.glasses = g
        self.markdown = md
        self.timers = tl
        self.timerEngine = te
        self.textSettings = ts
        self.router = rt
        self.battery = bm

        md.compositor = g.compositor
        md.glasses = g
        te.compositor = g.compositor
        te.markdownLibrary = md
        ts.library = md

        // Forward nested objectWillChange so SwiftUI views observing AppViewModel
        // re-render when any owned ObservableObject mutates.
        let forward: () -> Void = { [weak self] in
            DispatchQueue.main.async { self?.objectWillChange.send() }
        }
        g.objectWillChange.sink { _ in forward() }.store(in: &bag)
        md.objectWillChange.sink { _ in forward() }.store(in: &bag)
        tl.objectWillChange.sink { _ in forward() }.store(in: &bag)
        ts.objectWillChange.sink { _ in forward() }.store(in: &bag)
        budget.objectWillChange.sink { _ in forward() }.store(in: &bag)
        bm.objectWillChange.sink { _ in forward() }.store(in: &bag)
    }

    public func startUp() {
        glasses.startUp()
        timerEngine.start()
        // Restore persisted display state.
        let s = AppStore.shared.state
        glasses.statusBarHidden = s.statusBarHidden
        glasses.brightness = s.lastBrightness
        glasses.compositor.update { state in
            state.border.visible = s.borderVisible
        }
    }

    public func shutdown() {
        timerEngine.stop()
        glasses.disconnect()
    }

    public func handle(url: URL) {
        router.handle(url: url)
    }
}
