import Foundation
import Combine

public struct BatterySample: Codable, Equatable, Identifiable {
    public var id: TimeInterval { timestamp }
    public let timestamp: TimeInterval
    public let level: Int
    public let charging: Bool
    public var date: Date { Date(timeIntervalSince1970: timestamp) }
}

public struct BatteryDeviceHistory: Codable, Equatable {
    public var deviceName: String = ""
    public var samples: [BatterySample] = []
    public var firstSeen: TimeInterval = 0
    public var lastSeen: TimeInterval = 0

    public init() {}
}

public final class BatteryMonitor: ObservableObject {
    /// Nominal Z100 pack capacity (mAh). Used for the "mAh stored" display.
    /// Vuzix doesn't publish this precisely; ~120 mAh is a reasonable ballpark.
    public static let nominalCapacity_mAh: Double = 120.0

    @Published public private(set) var histories: [String: BatteryDeviceHistory] = [:]
    @Published public var selectedDeviceID: String? = nil

    private let url: URL
    private let queue = DispatchQueue(label: "vzglasses.battery", qos: .utility)
    private let logger: Logger
    private let minGap: TimeInterval = 20
    private let maxHistoryDays: TimeInterval = 30

    public init(logger: Logger = .shared) {
        self.logger = logger
        let fm = FileManager.default
        let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VZGlasses", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        self.url = dir.appendingPathComponent("battery.json")
        load()
        if selectedDeviceID == nil { selectedDeviceID = histories.keys.sorted().first }
    }

    // MARK: Recording

    public func record(deviceID: String, level: Int, charging: Bool) {
        let id = deviceID.trimmingCharacters(in: .whitespaces)
        guard !id.isEmpty, (0...100).contains(level) else { return }
        var h = histories[id] ?? BatteryDeviceHistory()
        if h.deviceName.isEmpty { h.deviceName = id }
        let now = Date().timeIntervalSince1970
        if let last = h.samples.last,
           last.level == level,
           last.charging == charging,
           now - last.timestamp < minGap {
            h.lastSeen = now
            histories[id] = h
            return
        }
        h.samples.append(BatterySample(timestamp: now, level: level, charging: charging))
        let cutoff = now - maxHistoryDays * 86400
        if h.samples.first.map({ $0.timestamp < cutoff }) == true {
            h.samples.removeAll { $0.timestamp < cutoff }
        }
        if h.firstSeen == 0 { h.firstSeen = h.samples.first?.timestamp ?? now }
        h.lastSeen = now
        histories[id] = h
        if selectedDeviceID == nil { selectedDeviceID = id }
        save()
    }

    // MARK: Reset / export

    public func reset(deviceID: String?) {
        if let id = deviceID {
            histories[id] = nil
            if selectedDeviceID == id { selectedDeviceID = histories.keys.sorted().first }
        } else {
            histories = [:]
            selectedDeviceID = nil
        }
        save()
        logger.info("Battery", "Reset \(deviceID ?? "all")")
    }

    @discardableResult
    public func exportSnapshot() -> URL? {
        let fm = FileManager.default
        let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VZGlasses", isDirectory: true)
        let stamp = ISO8601DateFormatter().string(from: Date())
            .replacingOccurrences(of: ":", with: "-")
        let out = dir.appendingPathComponent("battery-\(stamp).json")
        do {
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try enc.encode(histories)
            try data.write(to: out, options: .atomic)
            logger.info("Battery", "Exported → \(out.path)")
            return out
        } catch {
            logger.error("Battery", "export failed: \(error)")
            return nil
        }
    }

    // MARK: Queries

    public func samples(for deviceID: String?) -> [BatterySample] {
        guard let id = deviceID, let h = histories[id] else { return [] }
        return h.samples
    }

    public func deviceIDs() -> [String] {
        histories.keys.sorted()
    }

    /// Linear fit over the most recent continuous discharge run.
    /// Returns minutes-remaining + the slope in percent-per-hour (negative).
    public func prediction(for deviceID: String?, currentLevel: Int) -> (minutes: Int, slopePctPerHour: Double)? {
        let all = samples(for: deviceID)
        guard all.count >= 2 else { return nil }
        // Walk backward from the end to find a continuous non-charging run.
        var run: [BatterySample] = []
        var prevLevel = Int.max
        for s in all.reversed() {
            if s.charging { break }
            if s.level > prevLevel { break }  // level went up → not discharging
            run.append(s)
            prevLevel = s.level
        }
        guard run.count >= 2 else { return nil }
        let ordered = Array(run.reversed())
        // Simple two-point slope between the run endpoints.
        let first = ordered.first!
        let last = ordered.last!
        let dt = last.timestamp - first.timestamp
        let dl = Double(last.level - first.level)
        guard dt > 60 else { return nil }
        if dl >= 0 { return nil } // flat or rising → no useful rate
        let pctPerHour = (dl / dt) * 3600.0   // negative
        let hoursRemaining = Double(currentLevel) / -pctPerHour
        let minutes = Int((hoursRemaining * 60).rounded())
        return (max(0, minutes), pctPerHour)
    }

    // MARK: Persistence

    private struct OnDisk: Codable {
        var histories: [String: BatteryDeviceHistory]
        var selectedDeviceID: String?
    }

    private func save() {
        let snap = OnDisk(histories: histories, selectedDeviceID: selectedDeviceID)
        queue.async { [weak self] in
            guard let self = self else { return }
            do {
                let enc = JSONEncoder()
                enc.outputFormatting = [.sortedKeys]
                let data = try enc.encode(snap)
                try data.write(to: self.url, options: .atomic)
            } catch {
                self.logger.error("Battery", "save failed: \(error)")
            }
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: url) else { return }
        if let snap = try? JSONDecoder().decode(OnDisk.self, from: data) {
            self.histories = snap.histories
            self.selectedDeviceID = snap.selectedDeviceID
        } else if let bare = try? JSONDecoder().decode([String: BatteryDeviceHistory].self, from: data) {
            self.histories = bare
        }
    }
}

public extension BatteryMonitor {
    static func mAh(from level: Int) -> Double {
        Double(max(0, min(100, level))) / 100.0 * nominalCapacity_mAh
    }

    static func formatDuration(minutes: Int) -> String {
        if minutes <= 0 { return "—" }
        let h = minutes / 60
        let m = minutes % 60
        if h == 0 { return "\(m)m" }
        return "\(h)h \(m)m"
    }
}
