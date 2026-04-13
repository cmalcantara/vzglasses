import Foundation
import Combine

public enum LogLevel: String, Codable, CaseIterable {
    case debug = "DEBUG"
    case info  = "INFO"
    case warn  = "WARN"
    case error = "ERROR"
}

public struct LogEntry: Identifiable, Codable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let level: LogLevel
    public let category: String
    public let message: String

    public init(level: LogLevel, category: String, message: String) {
        self.id = UUID()
        self.timestamp = Date()
        self.level = level
        self.category = category
        self.message = message
    }
}

/// Single global logger. UI binds to `entries`. Sinks to file in the background.
public final class Logger: ObservableObject {
    public static let shared = Logger()

    @Published public private(set) var entries: [LogEntry] = []
    public let maxInMemory = 2000

    public let logFileURL: URL
    private let queue = DispatchQueue(label: "vzglasses.logger", qos: .utility)
    private let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()

    private init() {
        let fm = FileManager.default
        let logsDir = fm.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs", isDirectory: true)
            .appendingPathComponent("VZGlasses", isDirectory: true)
        try? fm.createDirectory(at: logsDir, withIntermediateDirectories: true)
        self.logFileURL = logsDir.appendingPathComponent("app.log")
        if !fm.fileExists(atPath: logFileURL.path) {
            fm.createFile(atPath: logFileURL.path, contents: nil)
        }
    }

    public func log(_ level: LogLevel, _ category: String, _ message: String) {
        let entry = LogEntry(level: level, category: category, message: message)
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.entries.append(entry)
            if self.entries.count > self.maxInMemory {
                self.entries.removeFirst(self.entries.count - self.maxInMemory)
            }
        }
        queue.async { [weak self] in
            self?.appendToFile(entry)
        }
    }

    public func debug(_ category: String, _ message: String) { log(.debug, category, message) }
    public func info(_ category: String, _ message: String)  { log(.info,  category, message) }
    public func warn(_ category: String, _ message: String)  { log(.warn,  category, message) }
    public func error(_ category: String, _ message: String) { log(.error, category, message) }

    private func appendToFile(_ entry: LogEntry) {
        let line = "\(formatter.string(from: entry.timestamp)) [\(entry.level.rawValue)] \(entry.category): \(entry.message)\n"
        guard let data = line.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: logFileURL) {
            defer { try? handle.close() }
            try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        }
    }

    public func clear() {
        DispatchQueue.main.async { self.entries.removeAll() }
        queue.async {
            try? "".write(to: self.logFileURL, atomically: true, encoding: .utf8)
        }
    }
}
