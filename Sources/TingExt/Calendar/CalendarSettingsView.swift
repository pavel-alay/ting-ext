import SwiftUI
import BobukCore
import CalendarCore

struct CalendarSettingsView: View {
    let ext: CalendarExtension
    @ObservedObject var store: CalendarStore
    let model: ScheduleModel
    @State private var hotkeyText = ""
    @State private var meetingHost = ""
    @State private var meetingPlatform: ScheduleMeetingPlatform = .trueConf
    @State private var hostError: String?

    private var sortedPlatforms: [ScheduleMeetingPlatform] {
        ScheduleMeetingPlatform.allCases.sorted {
            $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Calendar access") {
                    Text(accessText).foregroundStyle(accessColor)
                }
                switch model.access {
                case .notDetermined:
                    Button("Allow Calendar Access") { ext.controller.requestAccess() }
                case .denied, .restricted, .writeOnly:
                    Button("Open Calendar Privacy…") { ext.controller.openPrivacySettings() }
                case .fullAccess:
                    Button("Refresh Calendars") { ext.controller.refresh() }
                }
                Text("Ting Ext reads event times, titles, locations and availability. Notes are inspected only to detect known meeting links. It never changes events or stores their contents.")
                    .font(.caption).foregroundStyle(.secondary)
                if let error = model.error {
                    Text(error).font(.caption).foregroundStyle(Color.tingAmber)
                }
            } header: { SettingsSectionTitle("Access") }
            .id("schedule-access")

            Section {
                Toggle("Global hotkey", isOn: $store.settings.hotkeyEnabled)
                if store.settings.hotkeyEnabled {
                    HStack {
                        TextField("option+cmd+c", text: $hotkeyText).onSubmit(applyHotkey)
                        Text(Hotkey(string: hotkeyText)?.display ?? "not a hotkey").foregroundStyle(.secondary)
                        Button("Set", action: applyHotkey).disabled(Hotkey(string: hotkeyText) == nil)
                    }
                }
                Picker("Open events in (⌘O)", selection: $store.settings.openEventsIn) {
                    Text("Calendar").tag(ScheduleSettings.EventApp.calendar)
                    Text("Outlook").tag(ScheduleSettings.EventApp.outlook)
                }
                if store.settings.openEventsIn == .outlook {
                    Text("Outlook cannot be opened at one event from another app: ⌘O opens Outlook, and you find the day there.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } header: { SettingsSectionTitle("Opening") }

            if model.access.canRead {
                Section {
                    HStack {
                        Text(selectionSummary).font(.caption).foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        Button("All") { ext.selectAllCalendars() }.controlSize(.small)
                        Button("None") { ext.selectNoCalendars() }.controlSize(.small)
                    }
                    if model.calendars.isEmpty {
                        Text("No calendars are available in macOS Calendar.").foregroundStyle(.secondary)
                    } else {
                        ForEach(model.calendars) { calendar in
                            Toggle(isOn: Binding(
                                get: { model.calendarIsSelected(calendar.id) },
                                set: { ext.setCalendar(calendar.id, included: $0) })) {
                                HStack(spacing: 8) {
                                    Circle().fill(scheduleColor(calendar.colorHex)).frame(width: 8, height: 8)
                                        .accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(calendar.title)
                                        if !calendar.source.isEmpty {
                                            Text(calendar.source).font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                            .accessibilityLabel(calendar.source.isEmpty ? calendar.title : "\(calendar.title), \(calendar.source)")
                        }
                    }
                    Text("With All selected, new calendars appear automatically. An explicit selection stays fixed.")
                        .font(.caption).foregroundStyle(.secondary)
                } header: { SettingsSectionTitle("Calendars") }
                .id("schedule-calendars")
            }

            Section {
                ForEach(store.settings.meetingHosts) { entry in
                    HStack {
                        Text(entry.host).font(.system(size: 12, design: .monospaced))
                        Spacer()
                        Text(entry.platform.title).font(.caption).foregroundStyle(.secondary)
                        Button("Remove") { ext.removeMeetingHost(entry.host) }
                            .accessibilityLabel("Remove \(entry.platform.title) server \(entry.host)")
                    }
                }
                HStack {
                    TextField("", text: $meetingHost, prompt: Text("Domain, such as vc.company.com or *.vc.company.com"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                        .accessibilityLabel("Self-hosted meeting server")
                        .onSubmit(addMeetingHost)
                    Picker("Platform", selection: $meetingPlatform) {
                        ForEach(sortedPlatforms) { platform in
                            Text(platform.title).tag(platform)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityLabel("Meeting platform")
                    Button("Add", action: addMeetingHost)
                        .disabled(meetingHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .onChange(of: meetingHost) { hostError = nil }
                if let hostError {
                    Text(hostError).font(.caption).foregroundStyle(Color.tingAmber)
                }
                Text("Built-in meeting links work automatically. Add exact self-hosted domains (vc.company.com) or *.domain wildcards (*.vc.company.com) to match subdomains; custom hosts require a meeting path. TrueConf /c/ links open in the TrueConf app when installed, otherwise in the browser.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: { SettingsSectionTitle("Meeting servers") }
            .id("schedule-servers")

            if model.access.canRead {
                Section {
                    Button("Open Calendar") { ext.show() }
                } header: { SettingsSectionTitle("Preview") }
            }
        }
        .tingSettingsForm()
        .task { await model.refresh() }
        .onAppear { hotkeyText = store.settings.hotkey }
    }

    private func applyHotkey() {
        guard Hotkey(string: hotkeyText) != nil else { return }
        store.settings.hotkey = hotkeyText
    }

    private func addMeetingHost() {
        guard ext.addMeetingHost(meetingHost, platform: meetingPlatform) else {
            hostError = "Enter a host name, *.domain wildcard, or URL, such as vc.company.com."
            return
        }
        meetingHost = ""
        hostError = nil
    }

    private var accessText: String {
        switch model.access {
        case .notDetermined: "Not requested"
        case .restricted: "Restricted"
        case .denied: "Denied"
        case .writeOnly: "Write only"
        case .fullAccess: "Full access"
        }
    }

    private var accessColor: Color {
        model.access.canRead ? .secondary : .tingAmber
    }

    private var selectionSummary: String {
        guard let selected = store.settings.calendars else { return "All calendars" }
        return selected.isEmpty ? "No calendars" : "\(selected.count) selected"
    }

    private func scheduleColor(_ hex: String) -> Color {
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard clean.count == 6, let value = Int(clean, radix: 16) else { return .secondary }
        return Color(red: Double((value >> 16) & 0xFF) / 255,
                     green: Double((value >> 8) & 0xFF) / 255,
                     blue: Double(value & 0xFF) / 255)
    }
}
