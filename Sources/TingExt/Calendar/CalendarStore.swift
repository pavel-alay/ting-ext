// The `calendar` section of config.json: calendar selection, meeting servers and the hotkey.
import AppCore
import CalendarCore
import Combine
import Foundation

@MainActor
final class CalendarStore: ObservableObject {
    private let config: ConfigStore

    var settings: ScheduleSettings {
        get { config.config.calendar }
        set { config.config.calendar = newValue }
    }
    var problem: String? { config.problem }
    var onChange: ((ScheduleSettings) -> Void)?
    private var forward: AnyCancellable?

    init(config: ConfigStore) {
        self.config = config
        forward = config.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        config.observe { [weak self] old in
            guard let self, old.calendar != self.settings else { return }
            self.onChange?(old.calendar)
        }
    }
}
