import BobukCore
import Foundation
import Testing
@testable import AppCore
@testable import CalendarCore
@testable import TranslateCore

@Suite struct AppConfigTests {
    private func decode(_ json: String) throws -> AppConfig {
        try JSONDecoder().decode(AppConfig.self, from: Data(json.utf8))
    }

    @Test func writesSectionsAndReadsThemBack() throws {
        var config = AppConfig()
        config.appearance = .light
        config.translate.deepLKey = "k"
        config.calendar.hotkeyEnabled = true
        let data = try JSONEncoder().encode(config)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(object.keys) == ["appearance", "theme", "translate", "calendar"])
        #expect(try JSONDecoder().decode(AppConfig.self, from: data) == config)
    }

    @Test func aBrokenSectionCostsOnlyThatSection() throws {
        let config = try decode(#"{"appearance":"purple","theme":"nord","translate":{"deepLKey":"k"},"calendar":42}"#)
        #expect(config.appearance == .system)
        #expect(config.theme == ThemePaletteConfig(preset: .amber))
        #expect(config.translate.deepLKey == "k")
        #expect(config.calendar == ScheduleSettings())
    }

    @Test func emptyFileTakesDefaults() throws {
        #expect(try decode("{}") == AppConfig())
    }
}
