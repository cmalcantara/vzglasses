import Foundation

/// Pure functions: file content + filter marker + pagination → lines to display.
public enum TextPipeline {

    /// Strip a marker token from each line that contains it; lines without the
    /// marker are dropped if a non-empty marker is supplied. Whitespace around
    /// the marker is collapsed. Empty marker = passthrough (no filter).
    public static func filter(rawLines: [String], marker: String) -> [String] {
        let trimmedMarker = marker.trimmingCharacters(in: .whitespaces)
        guard !trimmedMarker.isEmpty else { return rawLines }
        return rawLines.compactMap { line -> String? in
            guard line.contains(trimmedMarker) else { return nil }
            // Strip the marker (any occurrence) and any trailing whitespace it leaves.
            var stripped = line.replacingOccurrences(of: trimmedMarker, with: "")
            // Collapse double spaces left behind.
            while stripped.contains("  ") {
                stripped = stripped.replacingOccurrences(of: "  ", with: " ")
            }
            stripped = stripped.trimmingCharacters(in: .whitespaces)
            return stripped
        }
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
