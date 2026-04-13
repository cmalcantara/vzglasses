import Foundation
import Combine

/// Observable wrapper around `TextSettingsModel` so SwiftUI can bind directly.
/// On change, persists to AppStore and asks the markdown library to re-push to
/// the compositor.
public final class TextSettingsStore: ObservableObject {
    @Published public var model: TextSettingsModel
    public weak var library: MarkdownLibrary?

    public init() {
        self.model = AppStore.shared.state.textSettings
    }

    public func apply() {
        AppStore.shared.mutate { $0.textSettings = self.model }
        library?.pushToCompositor()
        Logger.shared.info("Text", "Applied settings: size=\(model.fontSize) align=\(model.alignment) wrap=\(model.wrapMode)")
    }

    public func reset() {
        model = .default
        apply()
    }

    public func reload() {
        model = AppStore.shared.state.textSettings
    }
}
