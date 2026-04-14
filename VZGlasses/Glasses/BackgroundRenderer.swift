import Foundation
import AppKit
import CoreGraphics

/// Pure layout engine. Takes a RenderState, computes a sequence of DrawOps and a
/// "regions" map (which logical element occupies which screen rect). The
/// Compositor consumes the ops to drive the SDK Canvas, and uses the regions to
/// detect overlap warnings between markdown and timer overlays.
public struct DrawOp: Equatable {
    public enum Kind: Equatable {
        case clearAll
        case clearRect(CGRect)
        case drawText(String, fontFamily: String, fontSize: Int, color: InkColor, rect: CGRect)
        case drawHollowRect(CGRect, lineWidth: Int, color: InkColor)
    }
    public let kind: Kind
}

public struct RenderRegions: Equatable {
    public var border: CGRect?              // outermost border ring
    public var markdownLines: [CGRect]      // one rect per drawn line
    public var markdownBlock: CGRect?       // bounding box of all md lines
    public var timers: [UUID: CGRect]       // timer rect by config id

    public init() {
        self.border = nil
        self.markdownLines = []
        self.markdownBlock = nil
        self.timers = [:]
    }
}

public struct RenderResult: Equatable {
    public let ops: [DrawOp]
    public let regions: RenderRegions
    public let warnings: [String]
}

public enum BackgroundRenderer {

    /// Compute a full redraw plan for the supplied state.
    public static func render(_ state: RenderState) -> RenderResult {
        var ops: [DrawOp] = [DrawOp(kind: .clearAll)]
        var regions = RenderRegions()
        var warnings: [String] = []

        // 1. Border
        if state.border.visible {
            let inset = CGFloat(state.border.inset)
            let r = Display.bounds.insetBy(dx: inset, dy: inset)
            ops.append(DrawOp(kind: .drawHollowRect(r, lineWidth: state.border.thickness, color: state.border.color)))
            regions.border = r
        }

        // 2. Markdown
        if state.markdown.visible && !state.markdown.lines.isEmpty {
            let md = renderMarkdown(state.markdown)
            ops.append(contentsOf: md.ops)
            regions.markdownLines = md.lineRects
            regions.markdownBlock = md.blockRect
        }

        // 3. Timer overlays
        for overlay in state.timers where overlay.visible {
            let line = renderTimerOverlay(overlay)
            ops.append(contentsOf: line.ops)
            regions.timers[overlay.configID] = line.rect

            // Overlap warnings
            if let mdBlock = regions.markdownBlock, mdBlock.intersects(line.rect) {
                warnings.append("Timer '\(overlay.label)' overlaps markdown block")
            }
            for (otherID, otherRect) in regions.timers where otherID != overlay.configID {
                if otherRect.intersects(line.rect) {
                    warnings.append("Timer '\(overlay.label)' overlaps another timer")
                    break
                }
            }
        }

        return RenderResult(ops: ops, regions: regions, warnings: warnings)
    }

    // MARK: Markdown layout

    private struct MarkdownLayout {
        let ops: [DrawOp]
        let lineRects: [CGRect]
        let blockRect: CGRect?
    }

    private static func renderMarkdown(_ md: MarkdownState) -> MarkdownLayout {
        let s = md.settings
        let inset = CGRect(
            x: s.marginInsetX,
            y: s.marginInsetY,
            width: Display.width - 2 * s.marginInsetX,
            height: Display.height - 2 * s.marginInsetY
        )
        let font = resolveFont(family: s.fontFamily, size: s.fontSize)

        // Wrap each input line into one or more display lines, depending on wrap mode.
        let displayLines: [String] = md.lines.flatMap { rawLine -> [String] in
            switch s.wrapMode {
            case .wrap:
                return wrap(text: rawLine, font: font, maxWidth: inset.width)
            case .clip, .truncate:
                return [rawLine]
            }
        }

        // Measure each line's height. Floor at font metric height so descenders
        // (g, p, q, y) aren't clipped by tight boundingRect results.
        // Keep this in lock-step with LiveCanvasBackend.drawText's bitmap
        // height so layout doesn't pack lines tighter than the rasterized
        // bitmaps actually are (otherwise descenders of line N would overlap
        // the ascender box of line N+1 when composited).
        let metricHeight = ceil(font.ascender - font.descender + font.leading) + 10
        let lineHeights: [CGFloat] = displayLines.map { line in
            let attr = NSAttributedString(string: line.isEmpty ? " " : line, attributes: [.font: font])
            let r = attr.boundingRect(
                with: CGSize(width: inset.width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
            return max(ceil(r.height), metricHeight)
        }
        let totalHeight = lineHeights.reduce(0, +) + CGFloat(max(0, displayLines.count - 1) * s.lineSpacing)
        let blockSize = CGSize(width: inset.width, height: min(totalHeight, inset.height))
        let blockRect = s.anchor.place(size: blockSize, in: inset)

        var ops: [DrawOp] = []
        var lineRects: [CGRect] = []
        var cursorY = blockRect.minY

        for (i, line) in displayLines.enumerated() {
            if cursorY >= blockRect.maxY { break }
            let h = lineHeights[i]
            let lineWidth = measureWidth(line: line, font: font, maxWidth: inset.width)
            let xOrigin: CGFloat
            switch s.alignment {
            case .left:   xOrigin = inset.minX
            case .center: xOrigin = inset.minX + (inset.width - lineWidth) / 2
            case .right:  xOrigin = inset.maxX - lineWidth
            }
            let rect = CGRect(x: xOrigin, y: cursorY, width: lineWidth, height: h)
            let drawn: String
            switch s.wrapMode {
            case .wrap:     drawn = line
            case .truncate: drawn = truncate(line: line, font: font, maxWidth: inset.width)
            case .clip:     drawn = line // SDK will clip via maxWidth
            }
            ops.append(DrawOp(kind: .drawText(drawn,
                                              fontFamily: s.fontFamily,
                                              fontSize: s.fontSize,
                                              color: s.color,
                                              rect: rect)))
            lineRects.append(rect)
            cursorY += h + CGFloat(s.lineSpacing)
        }

        return MarkdownLayout(ops: ops, lineRects: lineRects, blockRect: blockRect)
    }

    // MARK: Timer overlay layout

    private struct OverlayLayout {
        let ops: [DrawOp]
        let rect: CGRect
    }

    private static func renderTimerOverlay(_ o: TimerOverlay) -> OverlayLayout {
        let font = resolveFont(family: o.fontFamily, size: o.fontSize)
        let attr = NSAttributedString(string: o.label, attributes: [.font: font])
        let bounds = attr.boundingRect(
            with: CGSize(width: Display.width, height: Display.height),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        // Keep this in lock-step with LiveCanvasBackend.drawText's bitmap
        // height so layout doesn't pack lines tighter than the rasterized
        // bitmaps actually are (otherwise descenders of line N would overlap
        // the ascender box of line N+1 when composited).
        let metricHeight = ceil(font.ascender - font.descender + font.leading) + 10
        let height = max(ceil(bounds.height), metricHeight)
        let size = CGSize(width: ceil(bounds.width) + 8, height: height + 6)
        let rect = o.anchor.place(size: size, in: Display.bounds.insetBy(dx: 8, dy: 8))
        let op = DrawOp(kind: .drawText(o.label,
                                        fontFamily: o.fontFamily,
                                        fontSize: o.fontSize,
                                        color: o.color,
                                        rect: rect))
        return OverlayLayout(ops: [op], rect: rect)
    }

    // MARK: Helpers

    public static func resolveFont(family: String, size: Int) -> NSFont {
        if let f = NSFont(name: family, size: CGFloat(size)) { return f }
        return NSFont.systemFont(ofSize: CGFloat(size))
    }

    public static func measureWidth(line: String, font: NSFont, maxWidth: CGFloat) -> CGFloat {
        let attr = NSAttributedString(string: line.isEmpty ? " " : line, attributes: [.font: font])
        let r = attr.boundingRect(
            with: CGSize(width: maxWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        return min(ceil(r.width), maxWidth)
    }

    /// Greedy word-wrap. Falls back to character break for words longer than line.
    public static func wrap(text: String, font: NSFont, maxWidth: CGFloat) -> [String] {
        if text.isEmpty { return [""] }
        let words = text.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        var lines: [String] = []
        var current = ""
        for word in words {
            let candidate = current.isEmpty ? word : current + " " + word
            if measureWidth(line: candidate, font: font, maxWidth: maxWidth) <= maxWidth {
                current = candidate
            } else {
                if !current.isEmpty { lines.append(current) }
                if measureWidth(line: word, font: font, maxWidth: maxWidth) > maxWidth {
                    // Hard break long word
                    var chunk = ""
                    for ch in word {
                        let next = chunk + String(ch)
                        if measureWidth(line: next, font: font, maxWidth: maxWidth) > maxWidth {
                            lines.append(chunk)
                            chunk = String(ch)
                        } else {
                            chunk = next
                        }
                    }
                    current = chunk
                } else {
                    current = word
                }
            }
        }
        if !current.isEmpty { lines.append(current) }
        return lines.isEmpty ? [""] : lines
    }

    public static func truncate(line: String, font: NSFont, maxWidth: CGFloat) -> String {
        if measureWidth(line: line, font: font, maxWidth: .greatestFiniteMagnitude) <= maxWidth {
            return line
        }
        var result = line
        while !result.isEmpty,
              measureWidth(line: result + "…", font: font, maxWidth: .greatestFiniteMagnitude) > maxWidth {
            result.removeLast()
        }
        return result + "…"
    }
}
