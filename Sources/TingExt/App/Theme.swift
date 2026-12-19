// One theme for every extension, plus the names the Calendar views draw with.
import AppKit
import BobukCore
import BobukSystem
import BobukUI
import Observation
import SwiftUI

@MainActor extension ThemeStore {
    static let app = ThemeStore(keys: StorageKeys(appearance: "tingExtAppearance", palette: "tingExtThemePalette"),
                                defaultAppearance: .system, defaultPreset: .amber)
}

extension Color {
    @MainActor static var tingPanel: Color { ThemeStore.app.tokens.panelColor }
    @MainActor static var tingInk: Color { ThemeStore.app.tokens.inkColor }
    @MainActor static var tingMuted: Color { ThemeStore.app.tokens.mutedColor }
    @MainActor static var tingAmber: Color { ThemeStore.app.tokens.accentColor }
    @MainActor static var tingStroke: Color { ThemeStore.app.tokens.lineColor }
    @MainActor static var tingElevated: Color { ThemeStore.app.tokens.elevatedColor }
    @MainActor static var tingSelection: Color { ThemeStore.app.tokens.selectionColor }
    @MainActor static var tingLink: Color { ThemeStore.app.tokens.linkColor }
    @MainActor static var tingSuccess: Color { ThemeStore.app.tokens.successColor }
    @MainActor static var tingDanger: Color { ThemeStore.app.tokens.dangerColor }
}

/// Text size of panels, changed by ⌘+ / ⌘− / ⌘0 and kept in UserDefaults.
@MainActor @Observable final class PanelTextScale {
    static let shared = PanelTextScale()
    private static let key = "panelTextScale"
    var value: CGFloat = {
        let stored = UserDefaults.standard.double(forKey: key)
        return stored > 0 ? CGFloat(stored) : 1
    }()

    /// ⌘+ (also ⌘=), ⌘− and ⌘0 on any keyboard layout and the keypad: 1, -1, or 0 for 100%; nil otherwise.
    static func zoomSteps(_ event: NSEvent) -> Int? {
        guard event.type == .keyDown else { return nil }
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard flags == .command || flags == [.command, .shift] else { return nil }
        switch event.keyCode {
        case 69: return 1
        case 78: return -1
        case 82: return 0
        default: break
        }
        switch KeyTranslator.latin(event.keyCode) {
        case "=", "+": return 1
        case "-": return -1
        case "0": return 0
        default: return nil
        }
    }

    func zoom(_ steps: Int) {
        let next = steps == 0 ? ChatTextScale.standard : ChatTextScale.stepped(Double(value), by: steps)
        guard CGFloat(next) != value else { return }
        value = CGFloat(next)
        UserDefaults.standard.set(next, forKey: Self.key)
    }
}

extension View {
    func tingPanelTextScale() -> some View { modifier(AppPanelTextScale()) }

    func tingSettingsForm() -> some View {
        formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .controlSize(.regular)
            .contentMargins(.horizontal, 4, for: .scrollContent)
            .contentMargins(.top, 8, for: .scrollContent)
    }
}

private struct AppPanelTextScale: ViewModifier {
    func body(content: Content) -> some View {
        content.environment(\.panelTextScale, PanelTextScale.shared.value)
    }
}

struct SettingsSectionTitle: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.primary)
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
    }
}

enum SettingsOpener {
    /// ⌘, by the Latin layout, so it also works with Russian or Ukrainian input.
    static func isShortcut(latin: String?, flags: NSEvent.ModifierFlags) -> Bool {
        latin == "," && flags.intersection([.command, .shift, .option, .control]) == .command
    }
}

@MainActor enum TingPickerStyle {
    static var palette: PickerPalette { ThemeStore.app.pickerPalette }
}

extension ButtonStyle where Self == QuietButtonStyle {
    /// BobukKit's quiet button in the app theme; `prominent` fills it with the accent.
    @MainActor static func tingQuiet(prominent: Bool = false) -> QuietButtonStyle {
        QuietButtonStyle(palette: TingPickerStyle.palette, prominent: prominent)
    }
}
