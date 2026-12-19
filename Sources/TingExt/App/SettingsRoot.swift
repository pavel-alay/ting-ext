// Settings: General (appearance, launch at login) and one page per extension.
import BobukSystem
import BobukUI
import SwiftUI

enum SettingsPage {
    static let general = "general"
    /// Posted with the page id as object when Settings is opened at a page.
    static let selectNotification = Notification.Name("TingExtSettingsSelect")
}

struct SettingsRoot: View {
    let extensions: [any PlaygroundExtension]
    let theme: ThemeStore
    @State var selection: String

    var body: some View {
        HStack(spacing: 0) {
            List(selection: $selection) {
                Label("General", systemImage: "gearshape").tag(SettingsPage.general)
                Section("Extensions") {
                    ForEach(extensions, id: \.id) { ext in
                        Label(ext.title, systemImage: ext.symbol).tag(ext.id)
                    }
                }
            }
            .listStyle(.sidebar)
            .frame(width: 180)
            Divider()
            detail.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onReceive(NotificationCenter.default.publisher(for: SettingsPage.selectNotification)) { note in
            if let page = note.object as? String { selection = page }
        }
    }

    @ViewBuilder private var detail: some View {
        if let ext = extensions.first(where: { $0.id == selection }) {
            ext.settingsView().id(ext.id)
        } else {
            GeneralSettings(theme: theme)
        }
    }
}

private struct GeneralSettings: View {
    let theme: ThemeStore
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var problem: String?

    var body: some View {
        Form {
            Section { ThemeSettingsFormRows(theme: theme) } header: { SettingsSectionTitle("Appearance") }
            Section {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in problem = LoginItem.setReportingError(on) }
                if let problem {
                    Text(problem).font(.caption).foregroundStyle(Color.tingDanger)
                }
            } header: { SettingsSectionTitle("System") }
        }
        .tingSettingsForm()
    }
}
