import Foundation

/// `~/.config/ting-ext/calendar.json`. nil `calendars` includes all current and future calendars; an array is an
/// explicit selection. `meetingHosts` maps custom or self-hosted server domains to a meeting platform.
public struct ScheduleSettings: Equatable, Sendable, Codable {
    private var calendarIDs: [String]?
    private var normalizedMeetingHosts: [ScheduleMeetingHost]

    public var calendars: [String]? {
        get { calendarIDs }
        set { calendarIDs = newValue.map(Self.normalized) }
    }

    public var meetingHosts: [ScheduleMeetingHost] {
        get { normalizedMeetingHosts }
        set { normalizedMeetingHosts = Self.normalizedHosts(newValue) }
    }

    public var hotkeyEnabled: Bool
    /// BobukKit `Hotkey` text, e.g. "option+cmd+c".
    public var hotkey: String
    /// Where ⌘O opens the focused event.
    public var openEventsIn: EventApp

    /// Calendar shows the event itself; Outlook has no link to one event from outside, so it only opens.
    public enum EventApp: String, Codable, Sendable, CaseIterable {
        case calendar, outlook
    }

    public init(calendars: [String]? = nil, meetingHosts: [ScheduleMeetingHost] = [],
                hotkeyEnabled: Bool = false, hotkey: String = "option+cmd+c", openEventsIn: EventApp = .calendar) {
        calendarIDs = calendars.map(Self.normalized)
        normalizedMeetingHosts = Self.normalizedHosts(meetingHosts)
        self.hotkeyEnabled = hotkeyEnabled
        self.hotkey = hotkey
        self.openEventsIn = openEventsIn
    }

    private enum CodingKeys: String, CodingKey {
        case calendars, meetingHosts, hotkeyEnabled, hotkey, openEventsIn
    }

    private struct LossyMeetingHost: Decodable {
        let value: ScheduleMeetingHost?
        init(from decoder: Decoder) throws {
            value = try? ScheduleMeetingHost(from: decoder)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = ScheduleSettings()
        let calendars = try container.decodeIfPresent([String].self, forKey: .calendars)
        let hosts = (try? container.decode([LossyMeetingHost].self, forKey: .meetingHosts)) ?? []
        self.init(calendars: calendars, meetingHosts: hosts.compactMap(\.value),
                  hotkeyEnabled: try container.decodeIfPresent(Bool.self, forKey: .hotkeyEnabled) ?? defaults.hotkeyEnabled,
                  hotkey: try container.decodeIfPresent(String.self, forKey: .hotkey) ?? defaults.hotkey,
                  openEventsIn: (try? container.decodeIfPresent(EventApp.self, forKey: .openEventsIn)) ?? defaults.openEventsIn)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if let calendarIDs {
            try container.encode(calendarIDs, forKey: .calendars)
        } else {
            try container.encodeNil(forKey: .calendars)
        }
        if !normalizedMeetingHosts.isEmpty { try container.encode(normalizedMeetingHosts, forKey: .meetingHosts) }
        try container.encode(hotkeyEnabled, forKey: .hotkeyEnabled)
        try container.encode(hotkey, forKey: .hotkey)
        try container.encode(openEventsIn, forKey: .openEventsIn)
    }

    /// Normalizes a hostname, `*.domain` wildcard, or HTTP(S) URL to a lowercased host (preserving
    /// an explicit leading `*.`) without port, path, or trailing dots.
    public static func normalizeHost(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let candidate = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard let components = URLComponents(string: candidate),
              let scheme = components.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              components.user == nil, components.password == nil,
              let rawHost = components.host else { return nil }
        var host = rawHost.lowercased()
        let isWildcard = host.hasPrefix("*.")
        if isWildcard { host.removeFirst(2) }
        while host.hasSuffix(".") { host.removeLast() }
        guard !host.isEmpty,
              !host.hasPrefix("."),
              !host.contains(".."),
              !host.contains("*"),
              host.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              !host.contains("/") else { return nil }
        return isWildcard ? "*.\(host)" : host
    }

    private static func normalized(_ ids: [String]) -> [String] { Array(Set(ids)).sorted() }
    private static func normalizedHosts(_ hosts: [ScheduleMeetingHost]) -> [ScheduleMeetingHost] {
        var byHost: [String: ScheduleMeetingPlatform] = [:]
        for entry in hosts { byHost[entry.host] = entry.platform }
        return byHost.sorted { $0.key < $1.key }
            .map { ScheduleMeetingHost(normalizedHost: $0.key, platform: $0.value) }
    }
}
