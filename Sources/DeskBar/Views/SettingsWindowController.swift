import AppKit

class SettingsWindowController: NSWindowController {
    static let contentSize = NSSize(width: 700, height: 612)

    convenience init(
        settings: TaskbarSettings,
        blacklistManager: BlacklistManager,
        pinnedAppManager: PinnedAppManager
    ) {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.contentSize),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "DeskBar Settings"
        window.center()
        self.init(window: window)

        let settingsView = SettingsView(
            settings: settings,
            pinnedAppManager: pinnedAppManager,
            blacklistManager: blacklistManager
        )
        window.contentView = settingsView
    }
}
