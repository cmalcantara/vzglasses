import Foundation

/// The full set of actions that can be triggered by the UI, keyboard shortcuts,
/// or external `vz://` URLs from Alfred / scripts. Adding a new feature means
/// adding a case here, handling it in CommandRouter, and (if URL-triggerable)
/// teaching URLCommandParser how to build it.
public enum Command: Equatable {
    // Connection
    case connectScan
    case disconnect

    // Display
    case showText
    case hideText
    case toggleText
    case showBorder
    case hideBorder
    case toggleBorder
    case hideStatusBar(Bool)
    case setBrightness(Int)

    // Text
    case textPageNext
    case textPagePrevious
    case textPageGoto(Int)
    case textSelectFile(name: String)        // by display name
    case textReload
    case textSetFilter(String)
    case textSetLinesPerPage(Int)

    // Timers
    case timerStart(name: String)
    case timerStop(name: String)
    case timerPause(name: String)
    case timerResume(name: String)
    case timerReset(name: String)
    case timerPreviewShow(name: String)
    case timerPreviewHide(name: String)
    case timerStopAll
}
