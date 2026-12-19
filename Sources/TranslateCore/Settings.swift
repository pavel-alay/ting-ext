import BobukCore
import Foundation

/// The `translate` section of `~/.config/ting-ext/config.json`.
/// Missing keys take their defaults, so older files keep working.
public struct TranslateSettings: Codable, Equatable, Sendable {
    public enum ReturnAction: String, Codable, Sendable {
        /// ↩ copies, ⌘↩ pastes.
        case copy
        /// ↩ pastes, ⌘↩ copies.
        case paste
    }

    public enum Pronunciation: String, Codable, Sendable {
        case american, british
    }

    public enum Proxy: String, Codable, Sendable {
        case system, none
    }

    public enum Engine: String, Codable, Sendable {
        case deepl, mock
    }

    public enum LearnFront: String, Codable, Sendable {
        /// Front: the English text; back: the other two and the pronunciation.
        case english
        /// Front: what was typed; back: the other two.
        case typed
    }

    public var hotkeyEnabled = false
    public var hotkey = "option+cmd+t"
    public var returnAction = ReturnAction.copy
    public var pronunciation = Pronunciation.american
    public var learnEnabled = false
    public var learnFront = LearnFront.english
    /// The DeepL API key. The file is written readable by the user only.
    public var deepLKey = ""
    /// When the panel opens after being closed this long, the field starts empty. 0: never.
    public var forgetAfterMinutes = 15
    /// Languages whose one-word rows get a dictionary entry in the detail pane.
    public var dictionaries: [Language] = Language.allCases
    /// The detail pane (dictionary entry or the selected row's full text) beside the rows; ⌘D flips it for the text.
    public var showDetails = true
    /// Synonyms next to one-word rows: English from the thesaurus, Polish and Russian through DeepL.
    public var synonyms = true
    /// `none`: connect directly, like curl, which does not read the macOS proxy settings. `system`: Apple's
    /// networking (URLSession) applies them, an auto-configuration (PAC) script included.
    public var proxy = Proxy.none
    /// `mock` translates from a small built-in word table: no key, no network, for tests.
    public var engine = Engine.deepl

    public init() {}

    /// True when the text of a panel closed at `closedAt` is to be forgotten at `now`.
    public func forgets(closedAt: Date?, now: Date) -> Bool {
        guard forgetAfterMinutes > 0, let closedAt else { return false }
        return now.timeIntervalSince(closedAt) >= TimeInterval(forgetAfterMinutes * 60)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = TranslateSettings()
        hotkeyEnabled = try c.decodeIfPresent(Bool.self, forKey: .hotkeyEnabled) ?? d.hotkeyEnabled
        hotkey = try c.decodeIfPresent(String.self, forKey: .hotkey) ?? d.hotkey
        returnAction = try c.decodeIfPresent(ReturnAction.self, forKey: .returnAction) ?? d.returnAction
        pronunciation = try c.decodeIfPresent(Pronunciation.self, forKey: .pronunciation) ?? d.pronunciation
        learnEnabled = try c.decodeIfPresent(Bool.self, forKey: .learnEnabled) ?? d.learnEnabled
        learnFront = try c.decodeIfPresent(LearnFront.self, forKey: .learnFront) ?? d.learnFront
        deepLKey = try c.decodeIfPresent(String.self, forKey: .deepLKey) ?? d.deepLKey
        forgetAfterMinutes = max(0, try c.decodeIfPresent(Int.self, forKey: .forgetAfterMinutes) ?? d.forgetAfterMinutes)
        synonyms = try c.decodeIfPresent(Bool.self, forKey: .synonyms) ?? d.synonyms
        showDetails = try c.decodeIfPresent(Bool.self, forKey: .showDetails) ?? d.showDetails
        proxy = (try? c.decodeIfPresent(Proxy.self, forKey: .proxy)) ?? d.proxy
        engine = (try? c.decodeIfPresent(Engine.self, forKey: .engine)) ?? d.engine
        dictionaries = try c.decodeIfPresent([Language].self, forKey: .dictionaries) ?? d.dictionaries
    }
}
