import Foundation

/// Codable settings persisted to Application Support / VZGlasses / state.json.
/// Holds the *configuration* the user has set up — file registry, timer registry,
/// markdown formatting choices. Runtime state lives in the engine controllers.
public struct PersistedState: Codable, Equatable {
    public var textFiles: [TextFileEntry] = []
    public var selectedFileID: UUID? = nil
    public var textSettings: TextSettingsModel = .init()
    public var timers: [TimerConfig] = []
    public var lastBrightness: Int = 15
    public var statusBarHidden: Bool = false
    public var borderVisible: Bool = false
    public var autoRefresh: Bool = true
    public var linesPerPage: Int = 6
    public var lineFilterMarker: String = ""
    public var hideCompletedTasks: Bool = false
    public var currentPage: Int = 0

    public init() {}
}

public final class AppStore {
    public static let shared = AppStore()

    private let url: URL
    private let queue = DispatchQueue(label: "vzglasses.appstore", qos: .utility)

    public private(set) var state: PersistedState

    private init() {
        let fm = FileManager.default
        let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VZGlasses", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        self.url = dir.appendingPathComponent("state.json")

        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(PersistedState.self, from: data) {
            self.state = decoded
        } else {
            self.state = PersistedState()
        }
    }

    public func mutate(_ block: (inout PersistedState) -> Void) {
        block(&state)
        save()
    }

    public func save() {
        let snapshot = state
        queue.async { [weak self] in
            guard let self = self else { return }
            do {
                let enc = JSONEncoder()
                enc.outputFormatting = [.prettyPrinted, .sortedKeys]
                let data = try enc.encode(snapshot)
                try data.write(to: self.url, options: .atomic)
            } catch {
                Logger.shared.error("AppStore", "save failed: \(error)")
            }
        }
    }
}
