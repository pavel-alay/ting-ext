// Calendar: Day, Week, Month and Year views of macOS Calendar, read only.
import AppKit
import BobukCore
import CalendarCore
import SwiftUI

@MainActor
final class CalendarExtension: PlaygroundExtension {
    let id = "calendar"
    let title = "Calendar"
    let symbol = "calendar"
    private static let hotkeyID: UInt32 = 2

    let store: CalendarStore
    let controller: ScheduleController

    init(config: ConfigStore, openSettings: @escaping () -> Void) {
        store = CalendarStore(config: config)
        let service = SchedulePreview.service() ?? EventKitScheduleService()
        controller = ScheduleController(model: ScheduleModel(service: service, modeDefaults: .standard))
        controller.onOpenSettings = openSettings
    }

    var hotkeyDisplay: String? {
        store.settings.hotkeyEnabled ? Hotkey(string: store.settings.hotkey)?.display : nil
    }

    func start() {
        store.onChange = { [weak self] old in self?.apply(old: old) }
        apply(old: nil)
    }

    func toggle() { controller.toggle() }
    func show() { controller.open() }

    /// `view`: day, week, month or year (or d, w, m, y).
    func open(options: [String: String]) {
        controller.open()
        guard let view = options["view"]?.lowercased(),
              let mode = ScheduleViewMode.allCases.first(where: { $0.rawValue == view || $0.title.lowercased() == view })
        else { return }
        controller.perform(.switchMode(mode))
    }

    func settingsView() -> AnyView {
        AnyView(CalendarSettingsView(ext: self, store: store, model: controller.model))
    }

    private func apply(old: ScheduleSettings?) {
        let settings = store.settings
        controller.configure(settings)
        guard old?.hotkeyEnabled != settings.hotkeyEnabled || old?.hotkey != settings.hotkey else { return }
        AppHotkeys.set(settings.hotkeyEnabled ? settings.hotkey : nil, id: Self.hotkeyID) { [weak self] in self?.toggle() }
    }

    // MARK: Settings actions

    func setCalendar(_ id: String, included: Bool) {
        let available = controller.model.calendars.map(\.id)
        var selected = Set(store.settings.calendars ?? available)
        if included { selected.insert(id) } else { selected.remove(id) }
        store.settings.calendars = selected.sorted()
        controller.refresh()
    }

    func selectAllCalendars() {
        store.settings.calendars = nil
        controller.refresh()
    }

    func selectNoCalendars() {
        store.settings.calendars = []
        controller.refresh()
    }

    @discardableResult
    func addMeetingHost(_ raw: String, platform: ScheduleMeetingPlatform) -> Bool {
        guard let entry = ScheduleMeetingHost(host: raw, platform: platform) else { return false }
        store.settings.meetingHosts.append(entry)
        controller.refresh()
        return true
    }

    func removeMeetingHost(_ host: String) {
        store.settings.meetingHosts = store.settings.meetingHosts.filter { $0.host != host }
        controller.refresh()
    }
}
