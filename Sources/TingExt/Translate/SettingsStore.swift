// The `translate` section of config.json and the learn list next to it.
import AppCore
import AppKit
import BobukCore
import BobukSystem
import Combine
import TranslateCore

@MainActor
final class SettingsStore: ObservableObject {
    private let config: ConfigStore

    var settings: TranslateSettings {
        get { config.config.translate }
        set { config.config.translate = newValue }
    }
    var deepLKey: String { settings.deepLKey }
    /// Why the settings or the learn list cannot be used, shown in Settings.
    var problem: String? { config.problem ?? learnProblem }
    @Published private var learnProblem: String?
    @Published private(set) var learnedFronts: Set<String> = []
    var onChange: ((TranslateSettings) -> Void)?

    let learnURL: URL
    private var forward: AnyCancellable?
    /// Hand edits of learn.csv apply at once. The folder is watched: saves replace the file.
    private var watcher: FileWatcher?

    init(config: ConfigStore) {
        self.config = config
        learnURL = config.folder.appendingPathComponent("learn.csv")
        forward = config.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        config.observe { [weak self] old in
            guard let self, old.translate != self.settings else { return }
            self.onChange?(old.translate)
        }
        learnedFronts = LearnCSV.fronts(in: readLearn())
        watcher = FileWatcher(folder: config.folder) { [weak self] in
            MainActor.assumeIsolated { self?.reloadLearn() }
        }
    }

    private func reloadLearn() {
        let fronts = LearnCSV.fronts(in: readLearn())
        if fronts != learnedFronts { learnedFronts = fronts }
    }

    func setDeepLKey(_ key: String) {
        settings.deepLKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Learn list

    /// Adds the entry, or removes it when its front is saved already. True when it is saved now.
    @discardableResult
    func toggleLearned(_ entry: LearnEntry) -> Bool {
        let front = LearnCSV.front(entry, settings.learnFront)
        guard !front.isEmpty else { return false }
        let csv = readLearn()
        let saved = learnedFronts.contains(front)
        let next = saved ? LearnCSV.removing(front: front, from: csv)
                         : LearnCSV.adding(LearnCSV.row(entry, front: settings.learnFront), to: csv)
        do {
            try SafeFile.write(Data(next.utf8), to: learnURL)
            learnedFronts = LearnCSV.fronts(in: next)
            learnProblem = nil
        } catch {
            learnProblem = "The learn list was not saved: \(error.localizedDescription)"
        }
        return !saved
    }

    func revealLearnFile() {
        if FileManager.default.fileExists(atPath: learnURL.path) {
            NSWorkspace.shared.activateFileViewerSelecting([learnURL])
        } else {
            NSWorkspace.shared.open(learnURL.deletingLastPathComponent())
        }
    }

    private func readLearn() -> String {
        (try? String(contentsOf: learnURL, encoding: .utf8)) ?? ""
    }
}
