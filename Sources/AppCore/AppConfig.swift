import BobukCore
import CalendarCore
import Foundation
import TranslateCore

/// `~/.config/ting-ext/config.json`: the app-wide look, then one section per extension.
///
///     { "appearance": "system", "theme": {…}, "translate": {…}, "calendar": {…}, "confetti": {…} }
///
/// A section that does not decode falls back to its defaults without costing the others.
public struct AppConfig: Codable, Equatable, Sendable {
    /// The app follows macOS, or stays light or dark.
    public enum Appearance: String, Codable, Sendable, CaseIterable {
        case system, light, dark
    }

    public var appearance = Appearance.system
    /// BobukKit's `ThemePaletteConfig`: `{"light": {"preset": "amber", "panel": "#…", "accent": "#…", …}, "dark": {…}}`.
    public var theme = ThemePaletteConfig(preset: .amber)
    public var translate = TranslateSettings()
    public var calendar = ScheduleSettings()
    public var confetti = ConfettiSettings()

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case appearance, theme, translate, calendar, confetti
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        appearance = (try? c.decodeIfPresent(Appearance.self, forKey: .appearance)) ?? .system
        theme = (try? c.decodeIfPresent(ThemePaletteConfig.self, forKey: .theme)) ?? ThemePaletteConfig(preset: .amber)
        translate = (try? c.decodeIfPresent(TranslateSettings.self, forKey: .translate)) ?? TranslateSettings()
        calendar = (try? c.decodeIfPresent(ScheduleSettings.self, forKey: .calendar)) ?? ScheduleSettings()
        confetti = (try? c.decodeIfPresent(ConfettiSettings.self, forKey: .confetti)) ?? ConfettiSettings()
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(appearance, forKey: .appearance)
        try c.encode(theme, forKey: .theme)
        try c.encode(translate, forKey: .translate)
        try c.encode(calendar, forKey: .calendar)
        try c.encode(confetti, forKey: .confetti)
    }
}
