import Foundation

/// Parses incoming `vz://` URLs into Commands.
///
/// Examples:
///   vz://text/show
///   vz://text/hide
///   vz://text/page/next
///   vz://text/page/prev
///   vz://text/page/3
///   vz://text/file/morning
///   vz://text/filter?q=%23vz
///   vz://text/lines/8
///   vz://text/reload
///   vz://display/border/show
///   vz://display/border/hide
///   vz://display/border/toggle
///   vz://display/statusbar/hide
///   vz://display/statusbar/show
///   vz://display/brightness/15
///   vz://timer/<name>/start
///   vz://timer/<name>/stop
///   vz://timer/<name>/preview/show
///   vz://timer/<name>/preview/hide
///   vz://timer/all/stop
///   vz://connect
///   vz://disconnect
public enum URLCommandParser {

    public static func parse(_ url: URL) -> Command? {
        guard url.scheme == "vz" else { return nil }
        var parts: [String] = []
        if let host = url.host, !host.isEmpty { parts.append(host) }
        let pathParts = url.pathComponents.filter { $0 != "/" }
        parts.append(contentsOf: pathParts)
        guard let head = parts.first else { return nil }
        let rest = Array(parts.dropFirst())
        let q = queryItems(url)

        switch head {
        case "connect": return .connectScan
        case "disconnect": return .disconnect

        case "text":
            return parseText(rest, q: q)

        case "display":
            return parseDisplay(rest, q: q)

        case "timer":
            return parseTimer(rest, q: q)

        default:
            return nil
        }
    }

    private static func parseText(_ p: [String], q: [String: String]) -> Command? {
        guard let head = p.first else { return nil }
        let rest = Array(p.dropFirst())
        switch head {
        case "show":   return .showText
        case "hide":   return .hideText
        case "toggle": return .toggleText
        case "reload": return .textReload
        case "page":
            guard let next = rest.first else { return nil }
            switch next {
            case "next": return .textPageNext
            case "prev", "previous": return .textPagePrevious
            default:
                if let n = Int(next) { return .textPageGoto(max(0, n - 1)) }
                return nil
            }
        case "file":
            guard let name = rest.first?.removingPercentEncoding ?? rest.first else { return nil }
            return .textSelectFile(name: name)
        case "filter":
            return .textSetFilter(q["q"] ?? "")
        case "lines":
            if let v = rest.first, let n = Int(v) { return .textSetLinesPerPage(n) }
            return nil
        default:
            return nil
        }
    }

    private static func parseDisplay(_ p: [String], q: [String: String]) -> Command? {
        guard let head = p.first else { return nil }
        let rest = Array(p.dropFirst())
        switch head {
        case "border":
            switch rest.first {
            case "show": return .showBorder
            case "hide": return .hideBorder
            case "toggle": return .toggleBorder
            default: return nil
            }
        case "statusbar":
            switch rest.first {
            case "hide": return .hideStatusBar(true)
            case "show": return .hideStatusBar(false)
            default: return nil
            }
        case "brightness":
            if let v = rest.first, let n = Int(v) { return .setBrightness(n) }
            return nil
        default:
            return nil
        }
    }

    private static func parseTimer(_ p: [String], q: [String: String]) -> Command? {
        guard p.count >= 2 else { return nil }
        let name = p[0].removingPercentEncoding ?? p[0]
        if name == "all" && p[1] == "stop" { return .timerStopAll }

        switch p[1] {
        case "start": return .timerStart(name: name)
        case "stop":  return .timerStop(name: name)
        case "pause": return .timerPause(name: name)
        case "resume": return .timerResume(name: name)
        case "reset": return .timerReset(name: name)
        case "preview":
            guard p.count >= 3 else { return nil }
            switch p[2] {
            case "show": return .timerPreviewShow(name: name)
            case "hide": return .timerPreviewHide(name: name)
            default: return nil
            }
        default: return nil
        }
    }

    private static func queryItems(_ url: URL) -> [String: String] {
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = comps.queryItems else { return [:] }
        var d: [String: String] = [:]
        for it in items {
            d[it.name] = it.value
        }
        return d
    }
}
