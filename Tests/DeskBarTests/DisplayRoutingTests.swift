import AppKit
import Testing
@testable import DeskBar

struct DisplayRoutingTests {
    typealias Window = RiftWorkspace.Window
    private let app = "org.example.App"

    private func window(_ id: UInt32, pid: Int32 = 23, index: UInt32? = nil, external: Bool = false) -> Window {
        Window(id: .init(pid: pid, idx: index ?? id + 900), bundleID: app,
               serverID: id, externallyManaged: external)
    }

    private func routes(local: [Window] = [], remote: [Window] = [], inactive: [Window] = []) -> [RiftWorkspace] {
        [
            RiftWorkspace(displayUUID: "laptop", isActive: true, windows: local),
            RiftWorkspace(displayUUID: "external", isActive: true, windows: remote),
            RiftWorkspace(displayUUID: "external", isActive: false, windows: inactive)
        ]
    }

    @Test
    func localWindowWinsEvenWithAnotherFocusedElsewhere() {
        let data = routes(local: [window(4), window(5)], remote: [window(2)])
        let result = DisplayRoute.select(in: data, destination: "laptop", pid: 23, bundleID: app, order: [2, 5, 4])
        #expect(result?.serverID == 5)
        #expect(result?.requiresMove == false)
    }

    @Test
    func mostRecentlyUsedRemoteWindowMovesByRiftIndex() throws {
        let data = routes(remote: [window(1), window(3)], inactive: [window(2)])
        let route = try #require(DisplayRoute.select(
            in: data, destination: "laptop", pid: 23, bundleID: app, order: [2, 1, 3]
        ))
        #expect(route.requiresMove)
        #expect(route.serverID == 2)
        #expect(route.moveArguments == ["execute", "display", "move-window", "--uuid", "laptop", "--window-id", "902"])
        #expect(route.focusArguments.suffix(2) == ["--window-server-id", "2"])
    }

    @Test
    func restoringATrayWindowDoesNotSelectAnotherLocalWindow() {
        let data = routes(local: [window(4)], remote: [window(1), window(3)])
        let selected = DisplayRoute.select(
            in: data, destination: "laptop", pid: 23, bundleID: app, order: [4, 1, 3], explicitID: 3
        )
        #expect(selected?.serverID == 3)
        #expect(selected?.requiresMove == true)
        #expect(DisplayRoute.select(in: data, destination: "laptop", pid: 23, bundleID: app,
                                    order: [4], explicitID: 7) == nil)
    }

    @Test
    func aNewWindowMustBelongToLaunchedProcessAndBeNew() {
        let data = routes(local: [window(4)], remote: [window(5, pid: 55), window(6)])
        let selected = DisplayRoute.select(
            in: data, destination: "laptop", pid: 23, bundleID: app, order: [4, 5, 6], excluding: [4]
        )
        #expect(selected?.serverID == 6)
        #expect(DisplayRoute.select(in: data, destination: "laptop", pid: 23, bundleID: app,
                                    order: [], excluding: [4, 6]) == nil)
    }

    @Test
    func rejectUnavailableDisplayUnmanagedOrAmbiguousWindow() {
        for data in [
            routes(remote: [window(5, external: true)]),
            routes(local: [window(6, pid: 45, index: 905)], remote: [window(5)]),
            routes(remote: [window(5), window(9)]),
            routes(remote: [window(5, pid: 25)]),
            routes(remote: [window(0)])
        ] {
            #expect(DisplayRoute.select(in: data, destination: "laptop", pid: 23, bundleID: app, order: []) == nil)
        }
        let data = routes(remote: [window(1)])
        #expect(DisplayRoute.select(in: data, destination: "removed", pid: 23, bundleID: app, order: []) == nil)
        #expect(DisplayRoute.select(in: data, destination: "laptop", pid: 23, bundleID: "different", order: []) == nil)
    }

    @Test
    func acceptsRift094JSON() throws {
        let data = Data(#"[{"display_uuid":"external","is_active":true,"windows":[{"id":{"pid":23,"idx":411},"window_server_id":512,"bundle_id":"org.example.App","externally_managed":false,"title":"untitled"}]}]"#.utf8)
        let spaces = try JSONDecoder().decode([RiftWorkspace].self, from: data)
        let route = try #require(DisplayRoute.select(
            in: spaces, destination: "external", pid: 23, bundleID: app, order: []
        ))
        #expect(route.serverID == 512)
        #expect(route.id.idx == 411)
        #expect(!route.requiresMove)
    }

    @MainActor
    @Test
    func popupAndPerApplicationExceptionsPersist() throws {
        let name = "RoutingTest.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = TaskbarSettings(defaults: defaults)
        #expect(settings.routingMode(for: app) == .system)
        let view = SettingsView(settings: settings, pinnedAppManager: PinnedAppManager(defaults: defaults),
                                blacklistManager: BlacklistManager())
        view.frame = NSRect(origin: .zero, size: SettingsWindowController.contentSize)
        let tabs = try #require(view.subviews.compactMap { $0 as? NSTabView }.first)
        let tab = try #require(tabs.tabViewItems.first { $0.label == "Behavior" })
        tabs.selectTabViewItem(tab)
        view.layoutSubtreeIfNeeded()
        let pane = try #require(tab.view)
        let stack = try #require(pane.subviews.compactMap { $0 as? NSStackView }.first)
        let popup = try #require(stack.arrangedSubviews.flatMap(\.subviews).first {
            $0.identifier?.rawValue == "DeskBar.displayRoutingMode"
        } as? NSPopUpButton)
        #expect(view.bounds.contains(popup.convert(popup.bounds, to: view)))
        #expect(popup.numberOfItems == 3)
        let action = try #require(popup.action)
        for mode in DisplayRoutingMode.allCases {
            popup.selectItem(withTitle: mode.title)
            _ = popup.target?.perform(action, with: popup)
            #expect(TaskbarSettings(defaults: defaults).routingMode(for: app) == mode)
        }
        settings.displayRoutingExceptions.insert(app)
        let restored = TaskbarSettings(defaults: defaults)
        #expect(restored.routingMode(for: app) == .system)
        #expect(restored.routingMode(for: "another") == .openOrMove)
        restored.displayRoutingExceptions.remove(app)
        #expect(TaskbarSettings(defaults: defaults).routingMode(for: app) == .openOrMove)
    }
}
