import SwiftUI
import AppKit

struct MarkdownColumn: View {
    @EnvironmentObject var vm: AppViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("MARKDOWN SETTINGS").font(.headline)

                statusBarAndBorder
                Divider()
                showHideTextSection
                Divider()
                FormattingSection(settings: vm.textSettings)
                Divider()
                actionsSection
            }
            .padding(10)
        }
        .frame(minWidth: 300, idealWidth: 340)
    }

    // MARK: Status bar + border

    private var statusBarAndBorder: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Hide default status bar (clock)", isOn: Binding(
                get: { vm.glasses.statusBarHidden },
                set: { vm.glasses.setStatusBarHidden($0); AppStore.shared.mutate { $0.statusBarHidden = vm.glasses.statusBarHidden } }
            ))
            .keyboardShortcut("h", modifiers: [.command, .shift])

            HStack {
                Button("Show border") { vm.router.run(.showBorder) }
                    .keyboardShortcut("b", modifiers: [.command])
                Button("Hide border") { vm.router.run(.hideBorder) }
                    .keyboardShortcut("b", modifiers: [.command, .shift])
            }
        }
    }

    // MARK: Show/hide text

    private var showHideTextSection: some View {
        HStack {
            Button("Show text") { vm.router.run(.showText) }
                .keyboardShortcut("t", modifiers: [.command])
            Button("Hide text") { vm.router.run(.hideText) }
                .keyboardShortcut("t", modifiers: [.command, .shift])
            Spacer()
            if let warns = warningSummary { Text(warns).foregroundColor(.orange).font(.caption) }
        }
    }

    private var warningSummary: String? {
        let w = vm.glasses.compositor.lastResult.warnings
        guard !w.isEmpty else { return nil }
        return "⚠︎ \(w.count) overlap warning\(w.count == 1 ? "" : "s")"
    }

    // MARK: Actions

    private var actionsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button("Apply") { vm.textSettings.apply() }
                    .keyboardShortcut(.return, modifiers: [.command])
                Button("Refresh") {
                    vm.markdown.reloadCurrent()
                    vm.markdown.pushToCompositor()
                }
            }
            Button("Reset formatting") { vm.textSettings.reset() }
                .foregroundColor(.red)
        }
    }
}

private struct FormattingSection: View {
    @ObservedObject var settings: TextSettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Format").font(.subheadline).bold()
            HStack {
                Text("Font").frame(width: 60, alignment: .leading)
                Picker("", selection: $settings.model.fontFamily) {
                    ForEach(FontCatalog.families, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
            }
            HStack {
                Text("Size").frame(width: 60, alignment: .leading)
                IntField(value: $settings.model.fontSize, range: 8...96, width: 50)
                Stepper("", value: $settings.model.fontSize, in: 8...96)
                    .labelsHidden()
                Text("px").foregroundColor(.secondary)
            }
            HStack {
                Text("Align").frame(width: 60, alignment: .leading)
                Picker("", selection: $settings.model.alignment) {
                    ForEach(TextAlign.allCases, id: \.self) { Text($0.display).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            HStack {
                Text("Wrap").frame(width: 60, alignment: .leading)
                Picker("", selection: $settings.model.wrapMode) {
                    ForEach(WrapMode.allCases, id: \.self) { Text($0.display).tag($0) }
                }
                .pickerStyle(.menu)
            }
            HStack {
                Text("Anchor").frame(width: 60, alignment: .leading)
                Picker("", selection: $settings.model.anchor) {
                    ForEach(AnchorPoint.allCases, id: \.self) { Text($0.display).tag($0) }
                }
                .pickerStyle(.menu)
            }
        }
    }
}

enum FontCatalog {
    static let families: [String] = {
        NSFontManager.shared.availableFontFamilies.sorted()
    }()
}

struct IntField: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    var width: CGFloat = 60
    var body: some View {
        TextField("", value: $value, formatter: {
            let f = NumberFormatter()
            f.allowsFloats = false
            f.minimum = NSNumber(value: range.lowerBound)
            f.maximum = NSNumber(value: range.upperBound)
            return f
        }())
        .textFieldStyle(.roundedBorder)
        .frame(width: width)
        .multilineTextAlignment(.trailing)
    }
}
