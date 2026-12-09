import Darwin
import Foundation

/// Watches the *parent directory* of the task file with a `DispatchSource`.
/// Directory-level watching is required because editors save atomically via
/// rename; the file's own inode changes and a file-level source would die.
@MainActor
final class DirectoryWatcher {
    private var source: (any DispatchSourceFileSystemObject)?
    private var debounceTask: Task<Void, Never>?
    private var onChange: (() -> Void)?

    func start(directory: URL, onChange: @escaping () -> Void) {
        stop()
        self.onChange = onChange

        let descriptor = open(directory.path, O_EVTONLY)
        guard descriptor >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor,
            eventMask: [.write, .rename, .delete, .attrib, .extend, .link],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor in
                self?.schedule()
            }
        }
        source.setCancelHandler {
            close(descriptor)
        }
        self.source = source
        source.resume()
    }

    func stop() {
        debounceTask?.cancel()
        debounceTask = nil
        source?.cancel()
        source = nil
        onChange = nil
    }

    private func schedule() {
        debounceTask?.cancel()
        debounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            self?.onChange?()
        }
    }
}
