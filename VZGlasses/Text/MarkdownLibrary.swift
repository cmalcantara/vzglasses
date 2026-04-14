import Foundation
import Combine

/// Owns the registered text/markdown files plus the currently selected file's
/// loaded content, the page index, the filter marker, and the lines per page.
/// Pushes the visible page into the Compositor's RenderState.
public final class MarkdownLibrary: ObservableObject {

    @Published public var entries: [TextFileEntry] = []
    @Published public var selectedID: UUID? = nil
    @Published public var rawLines: [String] = []
    @Published public var filteredLines: [String] = []
    @Published public var pages: [[String]] = []
    @Published public var pageIndex: Int = 0
    @Published public var linesPerPage: Int = 6
    @Published public var filterMarker: String = ""
    @Published public var hideCompletedTasks: Bool = false
    @Published public var autoRefresh: Bool = true
    @Published public var visible: Bool = false

    public weak var compositor: Compositor?
    public weak var glasses: GlassesController?

    private var watcher: FileWatcher?
    private var bag = Set<AnyCancellable>()
    public let logger: Logger

    public init(logger: Logger = .shared) {
        self.logger = logger
        loadFromStore()
        observe()
    }

    private func observe() {
        // NOTE: every sink below calls a method that reads `self.<property>`.
        // `@Published` emits its new value *in willSet* — that is, BEFORE the
        // stored property has been updated — so a synchronous sink that reads
        // `self.visible`, `self.filterMarker`, etc., gets the STALE value,
        // silently stamping the old state back into the compositor. The
        // `.receive(on: DispatchQueue.main)` hop defers the callback to the
        // next main runloop iteration, by which point didSet has completed
        // and `self.*` returns the fresh value. This specifically fixes
        // "text visibility keeps reverting" when TimerEngine sync toggles it.
        $linesPerPage
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.repaginate() }
            .store(in: &bag)
        $filterMarker
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refilter() }
            .store(in: &bag)
        $hideCompletedTasks
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refilter() }
            .store(in: &bag)
        $pageIndex
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.pushToCompositor() }
            .store(in: &bag)
        $visible
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.pushToCompositor() }
            .store(in: &bag)
        $selectedID
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] id in self?.handleSelectionChanged(id) }
            .store(in: &bag)
    }

    private func loadFromStore() {
        let s = AppStore.shared.state
        self.entries = s.textFiles
        self.selectedID = s.selectedFileID
        self.linesPerPage = s.linesPerPage
        self.filterMarker = s.lineFilterMarker
        self.hideCompletedTasks = s.hideCompletedTasks
        self.autoRefresh = s.autoRefresh
        self.pageIndex = s.currentPage
    }

    public func persist() {
        AppStore.shared.mutate { st in
            st.textFiles = self.entries
            st.selectedFileID = self.selectedID
            st.linesPerPage = self.linesPerPage
            st.lineFilterMarker = self.filterMarker
            st.hideCompletedTasks = self.hideCompletedTasks
            st.autoRefresh = self.autoRefresh
            st.currentPage = self.pageIndex
        }
    }

    // MARK: File registry

    public func addFile(_ url: URL, name: String? = nil) {
        let entry = TextFileEntry(name: name ?? url.lastPathComponent, path: url.path)
        entries.append(entry)
        if selectedID == nil { selectedID = entry.id }
        persist()
        logger.info("Text", "Added file \(entry.name)")
    }

    public func removeFile(_ id: UUID) {
        entries.removeAll { $0.id == id }
        if selectedID == id {
            selectedID = entries.first?.id
        }
        persist()
        logger.info("Text", "Removed file \(id)")
    }

    public func find(_ id: UUID) -> TextFileEntry? {
        entries.first { $0.id == id }
    }

    // MARK: Selection / load

    private func handleSelectionChanged(_ id: UUID?) {
        watcher?.stop()
        watcher = nil
        guard let id = id, let entry = find(id) else {
            rawLines = []
            refilter()
            return
        }
        loadFile(entry)
        if autoRefresh {
            startWatching(entry.url)
        }
        persist()
    }

    public func loadFile(_ entry: TextFileEntry) {
        do {
            rawLines = try TextPipeline.loadLines(from: entry.url)
            logger.info("Text", "Loaded \(entry.name) (\(rawLines.count) lines)")
            refilter()
        } catch {
            logger.error("Text", "Load failed \(entry.name): \(error)")
            rawLines = ["[Failed to read \(entry.name)]"]
            refilter()
        }
    }

    public func refilter() {
        filteredLines = TextPipeline.filter(
            rawLines: rawLines,
            marker: filterMarker,
            hideCompletedTasks: hideCompletedTasks
        )
        repaginate()
    }

    public func repaginate() {
        pages = TextPipeline.paginate(filteredLines, linesPerPage: linesPerPage)
        if pageIndex >= pages.count {
            pageIndex = max(0, pages.count - 1)
        }
        pushToCompositor()
    }

    public func reloadCurrent() {
        guard let id = selectedID, let entry = find(id) else { return }
        loadFile(entry)
    }

    // MARK: Pagination

    public func nextPage() {
        guard !pages.isEmpty else { return }
        pageIndex = (pageIndex + 1) % pages.count
        persist()
    }
    public func previousPage() {
        guard !pages.isEmpty else { return }
        pageIndex = (pageIndex - 1 + pages.count) % pages.count
        persist()
    }
    public func setPage(_ idx: Int) {
        guard !pages.isEmpty else { return }
        pageIndex = max(0, min(pages.count - 1, idx))
        persist()
    }

    public var currentPageLines: [String] {
        guard !pages.isEmpty, pageIndex < pages.count else { return [] }
        return pages[pageIndex]
    }

    // MARK: Auto-refresh

    public func setAutoRefresh(_ on: Bool) {
        autoRefresh = on
        if on, let id = selectedID, let entry = find(id) {
            startWatching(entry.url)
        } else {
            watcher?.stop()
            watcher = nil
        }
        persist()
    }

    private func startWatching(_ url: URL) {
        watcher = FileWatcher(url: url) { [weak self] in
            self?.logger.info("Text", "File changed — reloading")
            self?.reloadCurrent()
        }
        watcher?.start()
    }

    // MARK: Compositor push

    public func pushToCompositor() {
        guard let comp = compositor else { return }
        let lines = currentPageLines
        let settings = AppStore.shared.state.textSettings
        comp.update { state in
            state.markdown.visible = self.visible
            state.markdown.lines = lines
            state.markdown.settings = settings
        }
    }

    public func showOnGlasses() {
        visible = true
    }
    public func hideOnGlasses() {
        visible = false
    }
    public func toggleVisible() {
        visible.toggle()
    }
}
