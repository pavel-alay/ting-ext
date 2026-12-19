import Foundation
import Testing
@testable import CalendarCore

@Suite struct SchedulePanelSizeTests {
    private let roomy = CGSize(width: 3_000, height: 2_000)

    @Test func standardSizeBeforeAnyDrag() {
        #expect(SchedulePanelSize.size(stored: nil, available: roomy) == CGSize(width: 600, height: 680))
    }

    @Test func storedSizeIsKept() {
        let stored = CGSize(width: 900, height: 700)
        #expect(SchedulePanelSize.size(stored: stored, available: roomy) == stored)
    }

    @Test func clampsToScreenAndMinimum() {
        let small = CGSize(width: 500, height: 300)
        #expect(SchedulePanelSize.size(stored: CGSize(width: 900, height: 900), available: small)
            == CGSize(width: 500, height: 400))
        #expect(SchedulePanelSize.size(stored: CGSize(width: 100, height: 100), available: roomy)
            == CGSize(width: 600, height: 520))
    }

    @Test func minimumNeverExceedsScreen() {
        #expect(SchedulePanelSize.minimumSize(available: roomy) == CGSize(width: 600, height: 520))
        #expect(SchedulePanelSize.minimumSize(available: CGSize(width: 500, height: 450))
            == CGSize(width: 500, height: 450))
    }

    @Test func storedSizeIsRounded() {
        #expect(SchedulePanelSize.stored(from: CGSize(width: 900.4, height: 700.6)) == CGSize(width: 900, height: 701))
    }
}
