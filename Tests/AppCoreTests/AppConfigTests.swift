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
        #expect(Set(object.keys) == ["appearance", "theme", "translate", "calendar", "confetti"])
        #expect(try JSONDecoder().decode(AppConfig.self, from: data) == config)
    }

    @Test func aBrokenSectionCostsOnlyThatSection() throws {
        let config = try decode(#"{"appearance":"purple","theme":"nord","translate":{"deepLKey":"k"},"calendar":42}"#)
        #expect(config.appearance == .system)
        #expect(config.theme == ThemePaletteConfig(preset: .amber))
        #expect(config.translate.deepLKey == "k")
        #expect(config.calendar == ScheduleSettings())
    }

    @Test func confettiTakesDefaultsAndBounds() throws {
        let config = try decode(#"{"confetti":{"pieces":5000,"gravity":"heavy","shape":"cubes","spread":1}}"#)
        #expect(config.confetti == ConfettiSettings(pieces: 1000, spread: 10))
        #expect(ConfettiSettings(gravity: 0).gravity == 100)
        #expect(ConfettiSettings(size: 9).size == 3)
    }

    @Test func confettiStartsWithTheHolidaysAndPalettes() {
        let s = ConfettiSettings()
        #expect(s.emojiSets.map(\.name).contains("Halloween") && s.palettes.map(\.name).contains("Gold"))
        #expect(s.pieceEmoji.isEmpty && s.rgb.count == 8)
        #expect(ConfettiSettings(shape: .emoji, emojiSet: "Christmas").pieceEmoji.contains("❄️"))
    }

    @Test func confettiEmojiAndColorsFallBack() {
        let sets = [ConfettiSettings.EmojiSet(name: "Party", emoji: "🎉"),
                    ConfettiSettings.EmojiSet(name: "Mix", emoji: "🐱, 👍🏽 🏳️‍🌈")]
        #expect(ConfettiSettings(shape: .emoji, emojiSets: sets, emojiSet: "Mix").pieceEmoji == ["🐱", "👍🏽", "🏳️‍🌈"])
        #expect(ConfettiSettings(shape: .emoji, emojiSets: sets, emojiSet: "Gone").pieceEmoji == ["🎉"])
        #expect(ConfettiSettings(shape: .emoji, emojiSets: []).emojiSets == ConfettiSettings.defaultEmojiSets)
        #expect(ConfettiSettings(shape: .emoji, emojiSets: [.init(name: "Blank", emoji: " ")]).pieceEmoji == ["🎉"])
        let brand = [ConfettiSettings.ColorSet(name: "Brand", colors: ["#ff0000", "nope"])]
        #expect(ConfettiSettings(palettes: brand, palette: "Gone").rgb.count == 1)
        #expect(ConfettiSettings(palettes: []).palettes == ConfettiSettings.defaultPalettes)
        #expect(ConfettiSettings.colors(in: "ff0000, #00ff00 nope") == ["#FF0000", "#00FF00"])
    }

    @Test func skinToneGoesOnEveryPartThatTakesOne() {
        typealias Tone = ConfettiSettings.SkinTone
        #expect(Tone.dark.apply(to: "👍") == "👍🏿")
        #expect(Tone.light.apply(to: "👍🏿") == "👍🏻")
        #expect(Tone.none.apply(to: "👍🏿") == "👍")
        #expect(Tone.medium.apply(to: "🎉") == "🎉")
        #expect(!ConfettiSettings(shape: .emoji, emojiSet: "Party").takesSkinTone)
        #expect(ConfettiSettings(shape: .emoji, emojiSet: "Christmas").takesSkinTone)
        #expect(Tone.medium.apply(to: "☝️") == "☝🏽")
        #expect(Tone.mediumDark.apply(to: "🧑‍🎄") == "🧑🏾‍🎄")
    }

    @Test func confettiKeepsPaletteAndSkinToneAcrossShapes() throws {
        var config = AppConfig()
        config.confetti = ConfettiSettings(shape: .mixed, skinTone: .dark, palette: "Gold")
        config.confetti.shape = .emoji
        config.confetti.shape = .mixed
        let saved = try decode(String(decoding: try JSONEncoder().encode(config), as: UTF8.self))
        #expect(saved.confetti.palette == "Gold" && saved.confetti.skinTone == .dark)
    }

    @Test func emptyFileTakesDefaults() throws {
        #expect(try decode("{}") == AppConfig())
    }
}
