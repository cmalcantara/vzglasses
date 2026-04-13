import Foundation
import Combine

/// Single dispatch point for every action in the app. UI buttons, keyboard
/// shortcuts, and external `vz://` URLs all funnel through here so adding a
/// new entry point never duplicates business logic.
public final class CommandRouter: ObservableObject {
    public let glasses: GlassesController
    public let markdown: MarkdownLibrary
    public let timers: TimerLibrary
    public let engine: TimerEngine
    public let logger: Logger

    public init(
        glasses: GlassesController,
        markdown: MarkdownLibrary,
        timers: TimerLibrary,
        engine: TimerEngine,
        logger: Logger = .shared
    ) {
        self.glasses = glasses
        self.markdown = markdown
        self.timers = timers
        self.engine = engine
        self.logger = logger
    }

    public func handle(url: URL) {
        if let cmd = URLCommandParser.parse(url) {
            logger.info("URL", "\(url.absoluteString) → \(cmd)")
            run(cmd)
        } else {
            logger.warn("URL", "Unrecognized: \(url.absoluteString)")
        }
    }

    public func run(_ cmd: Command) {
        switch cmd {
        case .connectScan:
            glasses.startScan()
        case .disconnect:
            glasses.disconnect()

        case .showText:
            markdown.showOnGlasses()
        case .hideText:
            markdown.hideOnGlasses()
        case .toggleText:
            markdown.toggleVisible()

        case .showBorder:
            setBorder(true)
        case .hideBorder:
            setBorder(false)
        case .toggleBorder:
            let cur = glasses.compositor.snapshot().border.visible
            setBorder(!cur)

        case .hideStatusBar(let hide):
            glasses.setStatusBarHidden(hide)

        case .setBrightness(let n):
            glasses.setBrightness(n)

        case .textPageNext:
            markdown.nextPage()
        case .textPagePrevious:
            markdown.previousPage()
        case .textPageGoto(let i):
            markdown.setPage(i)
        case .textReload:
            markdown.reloadCurrent()
        case .textSelectFile(let name):
            if let entry = markdown.entries.first(where: { $0.name.lowercased() == name.lowercased() }) {
                markdown.selectedID = entry.id
            } else {
                logger.warn("Cmd", "No file named \(name)")
            }
        case .textSetFilter(let q):
            markdown.filterMarker = q
        case .textSetLinesPerPage(let n):
            markdown.linesPerPage = max(1, n)

        case .timerStart(let name):
            if let rt = timer(named: name) {
                if rt.state == .paused { engine.resumeTimer(rt.id) }
                else { engine.startTimer(rt.id) }
            }
        case .timerStop(let name):
            if let rt = timer(named: name) { engine.stopTimer(rt.id) }
        case .timerPause(let name):
            if let rt = timer(named: name) { engine.pauseTimer(rt.id) }
        case .timerResume(let name):
            if let rt = timer(named: name) { engine.resumeTimer(rt.id) }
        case .timerReset(let name):
            if let rt = timer(named: name) { engine.resetTimer(rt.id) }
        case .timerPreviewShow(let name):
            if let rt = timer(named: name) { engine.showPreview(rt.id) }
        case .timerPreviewHide(let name):
            if let rt = timer(named: name) { engine.hidePreview(rt.id) }
        case .timerStopAll:
            for rt in timers.runtimes { engine.stopTimer(rt.id) }
        }
    }

    private func setBorder(_ visible: Bool) {
        glasses.compositor.update { state in
            state.border.visible = visible
        }
        AppStore.shared.mutate { $0.borderVisible = visible }
    }

    private func timer(named name: String) -> TimerRuntime? {
        timers.runtimes.first { $0.config.name.lowercased() == name.lowercased() }
    }
}
