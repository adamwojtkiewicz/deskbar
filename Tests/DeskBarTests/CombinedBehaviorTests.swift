import AppKit
import Testing
@testable import DeskBar

@MainActor
struct CombinedBehaviorTests {
    @Test
    func behaviorTabFitsAndSavesAllThreeOptions() throws {
        let suite = "CombinedBehaviorTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = TaskbarSettings(defaults: defaults)
        settings.setIconSize(44)
        settings.taskbarHeight = 60
        let view = SettingsView(settings: settings, pinnedAppManager: PinnedAppManager(defaults: defaults),
                                blacklistManager: BlacklistManager())
        view.frame = NSRect(origin: .zero, size: SettingsWindowController.contentSize)
        let tabs = try #require(view.subviews.compactMap { $0 as? NSTabView }.first)
        let tab = try #require(tabs.tabViewItems.first { $0.label == "Behavior" })
        tabs.selectTabViewItem(tab)
        view.layoutSubtreeIfNeeded()
        let pane = try #require(tab.view)
        let stack = try #require(pane.subviews.compactMap { $0 as? NSStackView }.first)
        #expect(view.bounds.contains(tabs.frame))
        #expect(pane.bounds.contains(stack.frame))
        #expect(stack.frame.height >= stack.fittingSize.height)
        let buttons = stack.arrangedSubviews.flatMap { $0.subviews.compactMap { $0 as? NSButton } }
        for (title, state) in [
            ("Keep apps in a fixed order", true),
            ("Show unread counts on app icons", true),
            ("Group windows by screen side", false)
        ] {
            let button = try #require(buttons.first { $0.title == title })
            #expect(!button.isHiddenOrHasHiddenAncestor)
            #expect(view.bounds.contains(button.convert(button.bounds, to: view)))
            let action = try #require(button.action)
            button.state = state ? .on : .off
            _ = button.target?.perform(action, with: button)
        }
        let restored = TaskbarSettings(defaults: defaults)
        #expect(restored.keepAppOrder)
        #expect(restored.showUnreadCounts)
        #expect(!restored.groupWindowsByScreenSide)
        #expect(restored.effectiveIconSize == 44)
    }
}
