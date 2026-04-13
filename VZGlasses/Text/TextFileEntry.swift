import Foundation

/// A user-registered text/markdown source file. Stored in AppStore.
/// `bookmark` is a security-scoped bookmark blob — populated when sandbox is enabled.
public struct TextFileEntry: Codable, Identifiable, Equatable, Hashable {
    public var id: UUID
    public var name: String
    public var path: String
    public var bookmark: Data?

    public init(id: UUID = UUID(), name: String, path: String, bookmark: Data? = nil) {
        self.id = id
        self.name = name
        self.path = path
        self.bookmark = bookmark
    }

    public var url: URL { URL(fileURLWithPath: path) }
}
