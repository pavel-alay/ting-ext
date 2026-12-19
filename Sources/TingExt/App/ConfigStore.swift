// config.json: read, watched for hand edits, saved on every change (mode 600: it holds the DeepL key).
import AppCore
import BobukCore
import BobukSystem
import Foundation

@MainActor
final class ConfigStore: ObservableObject {
    static let paths = AppPaths(supportFolder: "TingExt", configFolder: "ting-ext", overrideVariable: "TING_EXT_CONFIG")

    @Published var config: AppConfig {
        didSet {
            guard config != oldValue else { return }
            save()
            for listener in listeners { listener(oldValue) }
        }
    }
    /// Why the file cannot be used, shown in Settings.
    @Published private(set) var problem: String?
    var folder: URL { store.url.deletingLastPathComponent() }

    private let store: JSONFileStore<AppConfig>
    private var listeners: [(AppConfig) -> Void] = []
    private var watcher: FileWatcher?

    init() {
        store = JSONFileStore(url: Self.paths.config) { AppConfig() }
        switch store.load() {
        case .missing(let value), .loaded(let value), .recovered(let value, _):
            config = value
        case .unreadable(let error):
            config = AppConfig()
            problem = error.localizedDescription
        }
        watcher = FileWatcher(folder: folder) { [weak self] in
            MainActor.assumeIsolated { self?.reload() }
        }
    }

    /// Called with the old config after each change, from Settings or a hand edit.
    func observe(_ listener: @escaping (AppConfig) -> Void) { listeners.append(listener) }

    /// Reads the file again; an unreadable file keeps the current config and says why.
    private func reload() {
        switch store.load() {
        case .loaded(let value), .recovered(let value, _):
            if value != config { config = value }
            if problem != nil { problem = nil }
        case .missing:
            break
        case .unreadable(let error):
            problem = error.localizedDescription
        }
    }

    private func save() {
        do {
            try store.save(config)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: store.url.path)
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
    }
}
