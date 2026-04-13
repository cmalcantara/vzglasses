import Foundation
import Combine

/// Owns the user's timer registry and the running TimerRuntimes.
/// The TimerEngine ticks them; UI binds to `runtimes`.
public final class TimerLibrary: ObservableObject {
    @Published public var runtimes: [TimerRuntime] = []
    @Published public var selectedID: UUID? = nil

    private var runtimeBag = Set<AnyCancellable>()

    public init() {
        loadFromStore()
    }

    private func wireRuntimes() {
        runtimeBag.removeAll()
        for rt in runtimes {
            rt.objectWillChange
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.objectWillChange.send() }
                .store(in: &runtimeBag)
        }
    }

    public func loadFromStore() {
        let configs = AppStore.shared.state.timers
        runtimes = configs.map { TimerRuntime(config: $0) }
        if selectedID == nil { selectedID = runtimes.first?.id }
        BudgetTracker.shared.activeTimerCount = runtimes.count
        wireRuntimes()
    }

    public func persist() {
        AppStore.shared.mutate { st in
            st.timers = self.runtimes.map { $0.config }
        }
    }

    public func addTimer(_ config: TimerConfig = TimerConfig()) {
        let rt = TimerRuntime(config: config)
        runtimes.append(rt)
        if selectedID == nil { selectedID = rt.id }
        BudgetTracker.shared.activeTimerCount = runtimes.count
        wireRuntimes()
        persist()
    }

    public func removeTimer(_ id: UUID) {
        runtimes.removeAll { $0.id == id }
        if selectedID == id { selectedID = runtimes.first?.id }
        BudgetTracker.shared.activeTimerCount = runtimes.count
        wireRuntimes()
        persist()
    }

    public func find(_ id: UUID) -> TimerRuntime? {
        runtimes.first { $0.id == id }
    }

    public func updateConfig(_ id: UUID, _ block: (inout TimerConfig) -> Void) {
        guard let rt = find(id) else { return }
        var c = rt.config
        block(&c)
        rt.config = c
        if rt.state == .stopped || rt.state == .preview {
            rt.remaining = c.durationSeconds
        }
        persist()
    }
}
