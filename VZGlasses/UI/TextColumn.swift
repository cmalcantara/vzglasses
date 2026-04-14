import SwiftUI
import UniformTypeIdentifiers

struct TextColumn: View {
    @EnvironmentObject var vm: AppViewModel
    @State private var showFileImporter = false
    @State private var jumpPageText: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            filesTable
            controls
            preview
        }
        .padding(10)
        .frame(minWidth: 280, idealWidth: 320)
    }

    private var header: some View {
        HStack {
            Text("TEXT CONTENT").font(.headline)
            Spacer()
            Button(action: { showFileImporter = true }) {
                Image(systemName: "plus")
            }
            .keyboardShortcut("n", modifiers: [.command])
            .help("Add a markdown / text file (⌘N)")
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.plainText, .text, .data, UTType(filenameExtension: "md") ?? .plainText],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                for url in urls { vm.markdown.addFile(url) }
            }
        }
    }

    private var filesTable: some View {
        List(selection: Binding(
            get: { vm.markdown.selectedID },
            set: { vm.markdown.selectedID = $0 }
        )) {
            ForEach(vm.markdown.entries) { entry in
                HStack {
                    Image(systemName: "doc.text")
                    VStack(alignment: .leading) {
                        Text(entry.name).font(.system(size: 13, weight: .medium))
                        Text(entry.path).font(.system(size: 10)).foregroundColor(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Button(action: { vm.markdown.removeFile(entry.id) }) {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                }
                .tag(entry.id as UUID?)
            }
        }
        .frame(minHeight: 120, maxHeight: 200)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Auto refresh on edit", isOn: Binding(
                get: { vm.markdown.autoRefresh },
                set: { vm.markdown.setAutoRefresh($0) }
            ))
            HStack {
                Text("Lines / page")
                Stepper(value: Binding(
                    get: { vm.markdown.linesPerPage },
                    set: { vm.markdown.linesPerPage = max(1, $0); vm.markdown.persist() }
                ), in: 1...40) {
                    Text("\(vm.markdown.linesPerPage)").monospacedDigit().frame(width: 30, alignment: .trailing)
                }
            }
            HStack {
                Text("Filter").frame(width: 50, alignment: .leading)
                TextField("e.g. #vz", text: Binding(
                    get: { vm.markdown.filterMarker },
                    set: { vm.markdown.filterMarker = $0; vm.markdown.persist() }
                ))
                .textFieldStyle(.roundedBorder)
            }
            Toggle("Hide completed tasks (- [x])", isOn: Binding(
                get: { vm.markdown.hideCompletedTasks },
                set: { vm.markdown.hideCompletedTasks = $0; vm.markdown.persist() }
            ))
            HStack {
                Button(action: { vm.markdown.previousPage() }) {
                    Label("Prev", systemImage: "chevron.left")
                }
                .keyboardShortcut("[", modifiers: [.command])
                Spacer()
                Text(pageLabel).monospacedDigit()
                Spacer()
                Button(action: { vm.markdown.nextPage() }) {
                    Label("Next", systemImage: "chevron.right")
                }
                .keyboardShortcut("]", modifiers: [.command])
            }
            HStack {
                TextField("Goto", text: $jumpPageText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 60)
                Button("Go") {
                    if let n = Int(jumpPageText) { vm.markdown.setPage(n - 1) }
                }
                Button("Reload") {
                    vm.markdown.reloadCurrent()
                }
                .keyboardShortcut("r", modifiers: [.command])
            }
        }
    }

    private var pageLabel: String {
        let n = vm.markdown.pages.count
        guard n > 0 else { return "no pages" }
        return "Page \(vm.markdown.pageIndex + 1) / \(n)"
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("PREVIEW").font(.caption).foregroundColor(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    if vm.markdown.currentPageLines.isEmpty {
                        Text("(empty)").italic().foregroundColor(.secondary)
                    } else {
                        ForEach(Array(vm.markdown.currentPageLines.enumerated()), id: \.offset) { _, line in
                            Text(line.isEmpty ? " " : line).font(.system(size: 12, design: .monospaced))
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            }
            .background(Color.black.opacity(0.05))
            .cornerRadius(4)
            .frame(minHeight: 100)
        }
    }
}
