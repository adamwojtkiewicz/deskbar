import Foundation

enum DisplayRoutingMode: String, CaseIterable {
    case system, open, openOrMove

    var title: String {
        switch self {
        case .system: return "Default"
        case .open: return "Open on clicked display"
        case .openOrMove: return "Open or move to clicked display"
        }
    }
}

/// A snapshot of Rift's global workspaces. Never use titles to identify a window.
/// The CLI takes the Rift index for moves and the full process/window pair for focus.
struct RiftWorkspace: Decodable {
    let displayUUID: String?
    let isActive: Bool
    let windows: [Window]

    enum CodingKeys: String, CodingKey {
        case displayUUID = "display_uuid", isActive = "is_active", windows
    }

    struct Window: Decodable {
        struct ID: Decodable, Equatable, Hashable {
            let pid: Int32
            let idx: UInt32
        }

        let id: ID
        let bundleID: String?
        let serverID: UInt32?
        let externallyManaged: Bool?

        enum CodingKeys: String, CodingKey {
            case id, bundleID = "bundle_id", serverID = "window_server_id"
            case externallyManaged = "externally_managed"
        }
    }
}

struct DisplayRoute: Equatable {
    let id: RiftWorkspace.Window.ID
    let serverID: UInt32
    let destination: String
    let requiresMove: Bool
    let isActive: Bool

    var moveArguments: [String] {
        ["execute", "display", "move-window", "--uuid", destination, "--window-id", String(id.idx)]
    }

    var focusArguments: [String] {
        ["execute", "window", "focus", "--window-id", "{\"pid\":\(id.pid),\"idx\":\(id.idx)}",
         "--window-server-id", String(serverID)]
    }

    /// Prefer the local taskbar's visible windows, then the application's focused
    /// window and front-to-back order. An explicit tray item always wins.
    static func select(
        in workspaces: [RiftWorkspace], destination: String, pid: Int32, bundleID: String,
        order: [UInt32], explicitID: UInt32? = nil, excluding previous: Set<UInt32> = []
    ) -> DisplayRoute? {
        guard workspaces.contains(where: { $0.displayUUID == destination && $0.isActive }) else { return nil }
        let all = workspaces.flatMap(\.windows)
        var candidates: [DisplayRoute] = []
        for workspace in workspaces {
            guard let display = workspace.displayUUID else { continue }
            for window in workspace.windows {
                guard window.id.pid == pid, window.bundleID == bundleID,
                      let serverID = window.serverID, serverID > 0, window.id.idx > 0,
                      !previous.contains(serverID), explicitID == nil || explicitID == serverID else { continue }
                // Refuse ambiguous indices, even across different processes.
                guard window.externallyManaged != true,
                      all.filter({ $0.id.idx == window.id.idx }).count == 1 else { return nil }
                candidates.append(DisplayRoute(
                    id: window.id, serverID: serverID, destination: destination,
                    requiresMove: display != destination, isActive: workspace.isActive
                ))
            }
        }
        let local = candidates.filter { !$0.requiresMove && $0.isActive }
        let eligible = local.isEmpty ? candidates : local
        for serverID in order {
            if let match = eligible.first(where: { $0.serverID == serverID }) { return match }
        }
        return eligible.count == 1 ? eligible[0] : nil
    }
}
