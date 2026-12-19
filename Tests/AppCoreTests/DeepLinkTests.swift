import Foundation
import Testing
@testable import AppCore

@Suite struct DeepLinkTests {
    private func link(_ string: String) -> DeepLink? { URL(string: string).flatMap(DeepLink.init) }

    @Test func panels() {
        #expect(link("ting-ext://translate")?.target == .panel(id: "translate", action: .show))
        #expect(link("ting-ext://Calendar/Toggle")?.target == .panel(id: "calendar", action: .toggle))
        #expect(link("ting-ext://calendar/show/")?.target == .panel(id: "calendar", action: .show))
    }

    @Test func options() {
        #expect(link("ting-ext://translate?text=s%C5%82owo%20dnia")?.options == ["text": "słowo dnia"])
        #expect(link("ting-ext://calendar?View=week")?.options == ["view": "week"])
    }

    @Test func settings() {
        #expect(link("ting-ext://settings")?.target == .settings(page: nil))
        #expect(link("ting-ext://settings/calendar")?.target == .settings(page: "calendar"))
    }

    @Test func rejects() {
        #expect(link("ting-ext://") == nil)
        #expect(link("ting-ext://calendar/delete") == nil)
        #expect(link("ting-ext://settings/a/b") == nil)
        #expect(link("https://calendar") == nil)
    }
}
