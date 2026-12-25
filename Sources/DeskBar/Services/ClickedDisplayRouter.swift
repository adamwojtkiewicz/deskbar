import AppKit
import ApplicationServices

/// An intent belongs to one app and one panel, even if the pointer subsequently
/// moves or the taskbar rebuilds during launch. Other launch sources are untouched.
@MainActor
final class ClickedDisplayRouter {
    static let shared = ClickedDisplayRouter()
    private var pending: [String: Task<Void, Never>] = [:]
    private let accessibility = AccessibilityService()

    static func uuid(for displayID: CGDirectDisplayID) -> String? {
        guard CGDisplayIsOnline(displayID) != 0,
              let value = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue()
        else { return nil }
        return CFUUIDCreateString(nil, value) as String
    }

    func click(
        bundleID: String?, application: NSRunningApplication?, displayID: CGDirectDisplayID,
        settings: TaskbarSettings, explicitWindow: CGWindowID? = nil,
        performDefault: @escaping @MainActor () -> Void
    ) {
        guard let bundleID, !bundleID.isEmpty else { return performDefault() }
        pending.removeValue(forKey: bundleID)?.cancel()
        let mode = settings.routingMode(for: bundleID)
        guard mode != .system, NSScreen.screens.count > 1,
              let destination = Self.uuid(for: displayID), let client = RiftClient.installed
        else { return performDefault() }

        let matches = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        guard application != nil || matches.count <= 1 else { return performDefault() }
        let running = application ?? matches.first
        pending[bundleID] = Task {
            defer { if !Task.isCancelled { pending[bundleID] = nil } }
            guard !Task.isCancelled else { return }
            @MainActor func stillRequested() -> Bool {
                !Task.isCancelled && settings.routingMode(for: bundleID) == mode &&
                    Self.uuid(for: displayID) == destination
            }

            // A minimized item identifies one existing window. In open-only mode
            // that window should always be restored using DeskBar's normal path.
            if explicitWindow != nil && mode == .open { return performDefault() }

            var previous = Set<CGWindowID>()
            var restoring = explicitWindow
            var alreadyActivated = false
            if let app = running, !app.isTerminated {
                let snapshot = await client.workspaces()
                guard !Task.isCancelled else { return }
                guard let snapshot, stillRequested(), !app.isTerminated else { return performDefault() }
                let pid = app.processIdentifier
                let order = windowOrder(pid: pid)
                let known = snapshot.flatMap(\.windows).filter { $0.id.pid == pid }
                if mode == .openOrMove, let route = DisplayRoute.select(
                    in: snapshot, destination: destination, pid: pid, bundleID: bundleID,
                    order: order, explicitID: explicitWindow
                ) {
                    if await place(route, application: app, client: client) || Task.isCancelled { return }
                    return performDefault()
                }

                if explicitWindow == nil && !known.isEmpty && bundleID != LauncherActivationPlanner.finderBundleIdentifier {
                    return performDefault()
                }
                // Minimized/hidden windows can disappear from Rift's query. Restore
                // the chosen one first, then wait specifically for its server ID.
                let elements = AXIsProcessTrusted() ? accessibility.enumerateWindows(for: app) : []
                let windows = elements.compactMap { element -> (CGWindowID, AXUIElement)? in
                    accessibility.getWindowID(for: element).map { ($0, element) }
                }
                if mode == .openOrMove, explicitWindow == nil, known.isEmpty {
                    let parked = windows.filter { app.isHidden || accessibility.isMinimized(element: $0.1) }
                    let preferred = order.compactMap { id in parked.first { $0.0 == id } }.first ?? parked.first
                    if let (id, element) = preferred {
                        restoring = id
                        alreadyActivated = restore(element, application: app)
                    }
                }
                // Exclude pre-existing windows even when Rift was not tracking them.
                if restoring == nil {
                    previous = Set(known.compactMap(\.serverID)).union(order).union(windows.map { $0.0 })
                }
            }

            guard !Task.isCancelled else { return }
            if !alreadyActivated { performDefault() }
            // Bound discovery to the launched app. Back off while waiting for
            // slow starts and never move more than one restored window.
            for delay in [100, 160, 240, 350, 500, 700, 900, 1200, 1500, 1800] {
                do { try await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000) } catch { return }
                guard stillRequested() else { return }
                let apps = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                guard let app = running ?? (apps.count == 1 ? apps.first : nil) else { continue }
                guard !app.isTerminated else { return }
                guard let workspaces = await client.workspaces(), stillRequested() else { return }
                guard let route = DisplayRoute.select(
                    in: workspaces, destination: destination, pid: app.processIdentifier,
                    bundleID: bundleID, order: windowOrder(pid: app.processIdentifier),
                    explicitID: restoring, excluding: previous
                ) else { continue }
                if route.requiresMove { _ = await place(route, application: app, client: client) }
                return
            }
        }
    }

    private func place(_ route: DisplayRoute, application: NSRunningApplication, client: RiftClient) async -> Bool {
        guard !Task.isCancelled, !application.isTerminated else { return false }
        if route.requiresMove {
            guard await client.run(route.moveArguments) != nil, !Task.isCancelled else { return false }
            // Rift may accept a command but decline a move (e.g. while dragging).
            guard let updated = await client.workspaces(), !Task.isCancelled,
                  updated.contains(where: { workspace in
                      workspace.displayUUID == route.destination &&
                      workspace.windows.contains { $0.id == route.id && $0.serverID == route.serverID }
                  }) else { return false }
        }
        guard !application.isTerminated else { return false }
        if application.isHidden { application.unhide() }
        if AXIsProcessTrusted(), let window = accessibility.enumerateWindows(for: application)
            .first(where: { accessibility.getWindowID(for: $0) == route.serverID }) {
            if restore(window, application: application) { return true }
        }
        if !route.requiresMove && !route.isActive { return false }
        return await client.run(route.focusArguments) != nil
    }

    private func restore(_ window: AXUIElement, application: NSRunningApplication) -> Bool {
        if application.isHidden { application.unhide() }
        if accessibility.isMinimized(element: window) {
            AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }
        return accessibility.raiseAndActivate(element: window, app: application)
    }

    private func windowOrder(pid: pid_t) -> [CGWindowID] {
        var ids = [CGWindowID]()
        if AXIsProcessTrusted() {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.15)
            var focused: CFTypeRef?
            if AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &focused) == .success,
               let focused, CFGetTypeID(focused) == AXUIElementGetTypeID(),
               let id = accessibility.getWindowID(for: focused as! AXUIElement) {
                ids.append(id)
            }
        }
        let windows = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]] ?? []
        for window in windows where window[kCGWindowOwnerPID as String] as? pid_t == pid {
            if (window[kCGWindowLayer as String] as? Int) == 0,
               let id = window[kCGWindowNumber as String] as? CGWindowID {
                ids.append(id)
            }
        }
        return ids
    }
}
