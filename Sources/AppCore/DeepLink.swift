import Foundation

/// A `ting-ext://` link, e.g. from a Ting binding:
///
///     ting-ext://translate                 show Translate
///     ting-ext://translate?text=słowo      show it with the text filled in
///     ting-ext://calendar/toggle           open or close Calendar
///     ting-ext://calendar?view=week        show Calendar in Day, Week, Month or Year view
///     ting-ext://settings/calendar         Settings at a page
public struct DeepLink: Equatable, Sendable {
    public static let scheme = "ting-ext"

    public enum Action: Equatable, Sendable {
        case show, toggle
    }

    public enum Target: Equatable, Sendable {
        /// An extension by its id ("translate", "calendar").
        case panel(id: String, action: Action)
        /// Settings, at a page id or General.
        case settings(page: String?)
    }

    public var target: Target
    /// Query items, lowercased names; the last value wins.
    public var options: [String: String]

    public init?(_ url: URL) {
        guard url.scheme?.lowercased() == Self.scheme,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let host = components.host?.lowercased(), !host.isEmpty else { return nil }
        let path = components.path.split(separator: "/").map { $0.lowercased() }
        var options: [String: String] = [:]
        for item in components.queryItems ?? [] { options[item.name.lowercased()] = item.value ?? "" }
        self.options = options
        if host == "settings" {
            guard path.count <= 1 else { return nil }
            target = .settings(page: path.first)
            return
        }
        switch path {
        case []: target = .panel(id: host, action: .show)
        case ["show"]: target = .panel(id: host, action: .show)
        case ["toggle"]: target = .panel(id: host, action: .toggle)
        default: return nil
        }
    }
}
