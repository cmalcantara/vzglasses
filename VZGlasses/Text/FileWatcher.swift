import Foundation

/// Lightweight per-file change watcher using a kqueue-based DispatchSource.
/// Coalesces events to a 250ms debounce window so editors that save via
/// rename-then-replace fire just once.
public final class FileWatcher {
    public let url: URL
    private var source: DispatchSourceFileSystemObject?
    private var fd: Int32 = -1
    private let queue = DispatchQueue(label: "vzglasses.filewatcher", qos: .utility)
    private var debounceWork: DispatchWorkItem?
    private let onChange: () -> Void
    public let debounce: TimeInterval = 0.25

    public init(url: URL, onChange: @escaping () -> Void) {
        self.url = url
        self.onChange = onChange
    }

    public func start() {
        stop()
        fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else {
            Logger.shared.error("FileWatcher", "open failed: \(url.path) errno=\(errno)")
            return
        }
        let s = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .extend, .rename, .delete, .attrib],
            queue: queue
        )
        s.setEventHandler { [weak self] in
            self?.scheduleFire()
            // For rename/delete (atomic save), reattach to the new inode.
            self?.reattachIfNeeded()
        }
        s.setCancelHandler { [weak self] in
            if let fd = self?.fd, fd >= 0 { close(fd) }
            self?.fd = -1
        }
        s.resume()
        source = s
    }

    private func scheduleFire() {
        debounceWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            DispatchQueue.main.async { self?.onChange() }
        }
        debounceWork = work
        queue.asyncAfter(deadline: .now() + debounce, execute: work)
    }

    private func reattachIfNeeded() {
        // If file no longer exists at fd, reopen by path.
        var st = stat()
        if fstat(fd, &st) != 0 || st.st_nlink == 0 {
            source?.cancel()
            source = nil
            // Brief delay then reopen
            queue.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                self?.start()
            }
        }
    }

    public func stop() {
        debounceWork?.cancel()
        source?.cancel()
        source = nil
    }

    deinit { stop() }
}
