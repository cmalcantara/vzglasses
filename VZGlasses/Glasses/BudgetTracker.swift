import Foundation

/// Tracks the SDK's hard caps on simultaneous canvas objects.
/// Used to keep timers from exceeding what the glasses can render.
public struct DisplayBudget {
    public let maxTextBlocks: Int = 7      // SDK cap on createText slots
    public let maxImages: Int = 3          // SDK cap on createImage slots
    public let maxAnimations: Int = 1      // SDK cap; counts against image cap

    /// VZGlasses uses background draws (drawStaticText) for both markdown and timers
    /// rather than text blocks, so the practical budget is unlimited bounding rects.
    /// We still expose a *display* budget so the UI can warn users about logical
    /// overlap and rect collisions before they hit weird rendering states.
    public let recommendedTimerSlots: Int = 4
}

public final class BudgetTracker: ObservableObject {
    public static let shared = BudgetTracker()
    public let budget = DisplayBudget()

    @Published public var activeTimerCount: Int = 0
    @Published public var activeImageCount: Int = 0

    public var timerCapacity: String {
        "\(activeTimerCount)/\(budget.recommendedTimerSlots)"
    }
    public var isOverTimerBudget: Bool { activeTimerCount > budget.recommendedTimerSlots }

    private init() {}
}
