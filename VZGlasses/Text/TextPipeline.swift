import Foundation

/// Pure functions: file content + filter marker + pagination → lines to display.
public enum TextPipeline {

    /// Strip a marker token from each line that contains it; lines without the
    /// marker are dropped if a non-empty marker is supplied. Whitespace around
    /// the marker is collapsed. Empty marker = passthrough (no filter).
    /// When `hideCompletedTasks` is true, any line containing `- [x]` (case
    /// insensitive) is dropped even if the marker matches; `- [ ]` lines are
    /// preserved.
    public static func filter(
        rawLines: [String],
        marker: String,
        hideCompletedTasks: Bool = false
    ) -> [String] {
        let trimmedMarker = marker.trimmingCharacters(in: .whitespaces)
        let markerEmpty = trimmedMarker.isEmpty
        return rawLines.compactMap { line -> String? in
            if hideCompletedTasks && isCompletedTask(line) { return nil }
            if markerEmpty { return line }
            guard line.contains(trimmedMarker) else { return nil }
            var stripped = line.replacingOccurrences(of: trimmedMarker, with: "")
            while stripped.contains("  ") {
                stripped = stripped.replacingOccurrences(of: "  ", with: " ")
            }
            stripped = stripped.trimmingCharacters(in: .whitespaces)
            return stripped
        }
    }

    /// True for a markdown checkbox line whose box is checked, e.g. `- [x] foo`
    /// or `* [X] foo`. Leading whitespace and list bullet variants are tolerated.
    public static func isCompletedTask(_ line: String) -> Bool {
        let trimmed = line.drop(while: { $0 == " " || $0 == "\t" })
        guard let first = trimmed.first, first == "-" || first == "*" || first == "+" else {
            return false
        }
        let afterBullet = trimmed.dropFirst().drop(while: { $0 == " " })
        guard afterBullet.hasPrefix("[") else { return false }
        let inside = afterBullet.dropFirst()
        guard let mark = inside.first, inside.dropFirst().first == "]" else { return false }
        return mark == "x" || mark == "X"
    }

    /// Slice an array of lines into pages of `linesPerPage`. Pagination is
    /// pre-wrap; the renderer wraps individual long lines on its own.
    public static func paginate(_ lines: [String], linesPerPage: Int) -> [[String]] {
        guard linesPerPage > 0, !lines.isEmpty else { return lines.isEmpty ? [] : [lines] }
        var pages: [[String]] = []
        var i = 0
        while i < lines.count {
            let end = min(i + linesPerPage, lines.count)
            pages.append(Array(lines[i..<end]))
            i = end
        }
        return pages
    }

    public static func loadLines(from url: URL) throws -> [String] {
        let content = try String(contentsOf: url, encoding: .utf8)
        return content.components(separatedBy: .newlines)
    }
}
