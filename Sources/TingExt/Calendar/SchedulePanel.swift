import AppKit
import BobukSystem
import BobukUI
import EventKit
import SwiftUI
import CalendarCore

final class SchedulePanel: BobukPanel {
    /// ⌘+ / ⌘− (1 or -1) and ⌘0 (0): the panel text scale.
    var onTextZoom: ((Int) -> Void)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let steps = PanelTextScale.zoomSteps(event), let onTextZoom { onTextZoom(steps); return true }
        return super.performKeyEquivalent(with: event)
    }

    /// The standard width; the card fills the window, so the visible edge is the resize edge.
    static let width: CGFloat = 600

    /// The schedule action of a key, given whether an input method is composing; nil passes the key on.
    var actionForKey: ((NSEvent, Bool) -> ScheduleKeyAction?)?
    var onAction: ((ScheduleKeyAction) -> Void)?
    var onRefresh: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onGearMenu: (() -> Void)?

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 620), kind: .launcher)
        // A titled window, as Chatta's: macOS puts its resize zone on the edge and a few points outside it.
        // A borderless one only resizes from a thin band inside the edge, over the content.
        styleMask.formUnion([.titled, .fullSizeContentView, .resizable])
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            standardWindowButton(button)?.isHidden = true
        }
        // Ting turns isMovable off here; Ting Ext panels move (PanelDragArea), so the default stays on, as in Chatta.
        onCommandKey = { [unowned self] event, _ in
            if KeyEquivalent.isCommand(event, latin: "r") {
                if !event.isARepeat { onRefresh?() }
                return true
            }
            if KeyEquivalent.isCommand(event, latin: "k") {
                if !event.isARepeat { onGearMenu?() }
                return true
            }
            if SettingsOpener.isShortcut(latin: KeyEquivalent.latin(of: event), flags: event.modifierFlags) {
                if !event.isARepeat { onOpenSettings?() }
                return true
            }
            return false
        }
    }

    /// A double-click on the hidden title bar zooms a titled window (System Settings › Desktop & Dock);
    /// the panel keeps the size the person dragged.
    override func zoom(_ sender: Any?) {}

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, let action = actionForKey?(event, KeyEquivalent.isComposing(in: self)) {
            onAction?(action)
            return
        }
        super.sendEvent(event)
    }
}

@MainActor
final class ScheduleController: NSObject {
    typealias OpenURL = (URL) -> Bool
    typealias CanOpenAppURL = (URL) -> Bool

    let model: ScheduleModel
    private var panel: SchedulePanel?
    private var observers: [NSObjectProtocol] = []
    private var clockLoop: Task<Void, Never>?
    private var safetyRefreshLoop: Task<Void, Never>?
    private var eventRefresh: Task<Void, Never>?
    private let presentsWindow: Bool
    private let openURL: OpenURL
    private let canOpenAppURL: CanOpenAppURL
    var onOpenSettings: (() -> Void)?

    var isOpen: Bool { model.isOpen }

    init(model: ScheduleModel, presentsWindow: Bool = true,
         canOpenAppURL: CanOpenAppURL? = nil, openURL: OpenURL? = nil) {
        self.model = model
        self.presentsWindow = presentsWindow
        self.canOpenAppURL = canOpenAppURL ?? { NSWorkspace.shared.urlForApplication(toOpen: $0) != nil }
        self.openURL = openURL ?? { NSWorkspace.shared.open($0) }
        super.init()
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            })
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            })
        observers.append(NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.calendarStoreDidChange() }
            })
    }

    deinit {
        clockLoop?.cancel()
        safetyRefreshLoop?.cancel()
        eventRefresh?.cancel()
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }

    func configure(_ settings: ScheduleSettings) {
        let changed = model.selectedCalendarIDs != settings.calendars || model.meetingHosts != settings.meetingHosts
        model.configure(settings)
        if changed && isOpen { refresh() }
    }

    private func openMeetingURL(_ url: URL, nativeAppURL: URL?) -> Bool {
        if let appURL = nativeAppURL, canOpenAppURL(appURL) {
            return openURL(appURL) || openURL(url)
        }
        return openURL(url)
    }

    private func refreshIfIdle() async {
        guard eventRefresh == nil, !model.isLoading else { return }
        await refreshSchedule()
    }

    private func refreshSchedule(at date: Date = Date(), calendar: Calendar = .autoupdatingCurrent) async {
        await model.refresh(at: date, calendar: calendar)
    }

    func advanceClock(to date: Date = Date(), calendar: Calendar = .autoupdatingCurrent) async {
        guard isOpen else { return }
        if eventRefresh == nil, model.needsNewScheduleWindow(at: date, calendar: calendar) {
            // A new local day or time zone moves the seven-day EventKit query window.
            await refreshSchedule(at: date, calendar: calendar)
        } else {
            model.updateNow(date)
        }
    }

    private func calendarStoreDidChange() {
        model.calendarStoreDidChange()
        guard isOpen else { return }
        eventRefresh?.cancel()
        eventRefresh = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            guard let self else { return }
            self.eventRefresh = nil
            await self.refreshSchedule()
            if self.isOpen { await self.model.loadBrowse() }
        }
    }

    func toggle() {
        if isOpen { close() } else { open() }
    }

    func open(eventID: String? = nil) {
        if isOpen {
            if let eventID { model.selectEvent(eventID) }
            return
        }
        model.setOpen(true)
        if let eventID { model.selectEvent(eventID) }
        // A view chosen before access was known (a `?view=` link on a closed panel) loads once it is.
        Task {
            await refreshIfIdle()
            await model.loadBrowse()
        }
        clockLoop?.cancel()
        clockLoop = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
                guard let self, self.isOpen else { return }
                await self.advanceClock()
            }
        }
        guard presentsWindow else { return }
        let panel = self.panel ?? makePanel()
        place(panel, in: Screens.underPointer?.visibleFrame)
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
    }

    func close() {
        guard isOpen else { return }
        clockLoop?.cancel()
        clockLoop = nil
        model.setOpen(false)
        panel?.orderOut(nil)
    }

    func refresh() {
        eventRefresh?.cancel()
        eventRefresh = nil
        model.browser.invalidate()
        Task {
            await refreshSchedule()
            await model.loadBrowse()
        }
    }

    func perform(_ action: ScheduleKeyAction) {
        switch model.apply(action) {
        case .handled: break
        case .load: Task { await model.loadBrowse() }
        case .join: join()
        case .open: openEvent()
        }
    }

    /// ⌘O: the event in Calendar.app, or Outlook as Settings choose (Outlook only opens: no link reaches one
    /// event from outside).
    func openEvent() {
        guard let event = model.joinTarget else { return }
        switch model.openEventsIn {
        case .calendar:
            guard let url = event.calendarURL, openURL(url) else {
                return model.showMessage("Could not open \(event.title) in Calendar.")
            }
        case .outlook:
            guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.microsoft.Outlook") else {
                return model.showMessage("Outlook is not installed.")
            }
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        }
        close()
    }

    /// ⌘+ / ⌘− (1 or -1) and ⌘0 (0), from the keys or the gear menu.
    func zoomText(_ steps: Int) {
        PanelTextScale.shared.zoom(steps)
        if let panel { place(panel, in: panel.screen?.visibleFrame) }
    }

    func keyAction(_ event: NSEvent, composing: Bool) -> ScheduleKeyAction? {
        let flags = event.modifierFlags
        var modifiers: ScheduleKeyModifiers = []
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.control) { modifiers.insert(.control) }
        return ScheduleKeys.action(keyCode: event.keyCode, latin: KeyEquivalent.latin(of: event), modifiers: modifiers,
                                   composing: composing, mode: model.mode, paneFocused: model.browser.paneFocused,
                                   hasFocusedEvent: model.browser.focusedEventID != nil)
    }
    func requestAccess() {
        Task {
            await model.requestAccess()
        }
    }

    func join(rowID: String? = nil) {
        guard !model.isSnapshotStale else {
            model.showMessage("Calendar changed. Try again after it refreshes.")
            return
        }
        if let rowID { model.select(rowID) }
        guard let event = model.joinTarget else { return }
        guard let meeting = event.meeting else {
            model.showMessage("No meeting link found in \(event.title).")
            return
        }
        guard openMeetingURL(meeting.url, nativeAppURL: meeting.nativeAppURL) else {
            model.showMessage("Could not open the \(meeting.platform.title) meeting.")
            return
        }
        close()
    }

    func openPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") else { return }
        NSWorkspace.shared.open(url)
    }

    /// Size and place the panel on open, on the screen under the pointer. ⌘+ / ⌘− / ⌘0 change only the text,
    /// as in Chatta.
    private func place(_ panel: SchedulePanel, in visible: NSRect?) {
        guard let visible else { return }
        let top = PanelPlacement.top(in: visible, anchor: .upper())
        let available = CGSize(width: visible.width - 40, height: top - visible.minY - 20)
        let size = SchedulePanelSize.size(stored: Self.storedPanelSize, available: available)
        panel.minSize = SchedulePanelSize.minimumSize(available: available)
        model.maxCardWidth = size.width
        let frame = PanelPosition.frame(key: "calendar", size: size)
            ?? NSRect(x: visible.midX - size.width / 2, y: top - size.height, width: size.width, height: size.height)
        panel.setFrame(frame, display: false)
    }

    private static let panelSizeKey = "scheduleCardSize"

    /// The size dragged last, in base points; one size for every view and screen.
    private static var storedPanelSize: CGSize? {
        get {
            guard let pair = UserDefaults.standard.array(forKey: panelSizeKey) as? [Double], pair.count == 2 else { return nil }
            return CGSize(width: pair[0], height: pair[1])
        }
        set {
            guard let newValue else { return UserDefaults.standard.removeObject(forKey: panelSizeKey) }
            UserDefaults.standard.set([Double(newValue.width), Double(newValue.height)], forKey: panelSizeKey)
        }
    }

    private func panelDidResize(_ panel: SchedulePanel, ended: Bool) {
        model.maxCardWidth = panel.frame.width
        guard ended else { return }
        Self.storedPanelSize = SchedulePanelSize.stored(from: panel.frame.size)
    }

    private func makePanel() -> SchedulePanel {
        let panel = SchedulePanel()
        panel.bindTheme(.app)
        PanelPosition.watch(panel, key: "calendar") { [weak self, weak panel] in
            guard let self, let panel else { return }
            self.place(panel, in: Screens.underPointer?.visibleFrame)
        }
        panel.onTextZoom = { [weak self] steps in self?.zoomText(steps) }
        panel.onDismiss = { [weak self] _ in self?.close() }
        panel.actionForKey = { [weak self] event, composing in self?.keyAction(event, composing: composing) }
        panel.onAction = { [weak self] action in self?.perform(action) }
        for (name, ended) in [(NSWindow.didResizeNotification, false), (NSWindow.didEndLiveResizeNotification, true)] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: panel, queue: .main) {
                [weak self, weak panel] _ in
                MainActor.assumeIsolated {
                    guard let self, let panel, panel.inLiveResize || ended else { return }
                    self.panelDidResize(panel, ended: ended)
                }
            })
        }
        panel.onRefresh = { [weak self] in self?.refresh() }
        panel.onOpenSettings = { [weak self] in self?.onOpenSettings?() }
        let gear = GearMenu()
        panel.onGearMenu = { gear.show() }
        let view = ScheduleView(model: model,
                                onRefresh: { [weak self] in self?.refresh() },
                                onRequestAccess: { [weak self] in self?.requestAccess() },
                                onOpenPrivacy: { [weak self] in self?.openPrivacySettings() },
                                onSelect: { [weak self] id in self?.model.select(id) },
                                onJoin: { [weak self] id in self?.join(rowID: id) },
                                onOpenSettings: { [weak self] in self?.onOpenSettings?() },
                                onAction: { [weak self] action in self?.perform(action) },
                                onFocusEvent: { [weak self] id in self?.model.browser.focus(id) },
                                onClose: { [weak self] in self?.close() },
                                onZoom: { [weak self] in self?.zoomText($0) },
                                gear: gear)
        let hosting = NSHostingView(rootView: view)
        hosting.sizingOptions = []
        // The hidden title bar is a safe area: by default SwiftUI starts the card 28 points below the window's top,
        // so the top edge you see is not the window's (and not its resize edge). Chatta's ChromeWindow.hosting
        // does the same.
        hosting.safeAreaRegions = []
        panel.contentView = hosting
        self.panel = panel
        return panel
    }

    func suspendKeys() { panel?.suspendDismissal() }
    func resumeKeys() { panel?.resumeDismissal() }
}
