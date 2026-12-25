import Foundation

/// A launch agent has a minimal PATH. Invoke Homebrew's CLI directly, without a shell.
struct RiftClient {
    let executable: URL
    static var installed: RiftClient? {
        ["/opt/homebrew/bin/rift-cli", "/usr/local/bin/rift-cli"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
            .map { RiftClient(executable: URL(fileURLWithPath: $0)) }
    }

    func workspaces() async -> [RiftWorkspace]? {
        guard let data = await run(["query", "workspaces"]) else { return nil }
        return try? JSONDecoder().decode([RiftWorkspace].self, from: data)
    }

    /// Don't block AppKit on IPC or a full stdout pipe. A stalled CLI must
    /// never prevent a normal app launch.
    func run(_ arguments: [String]) async -> Data? {
        guard !Task.isCancelled else { return nil }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                let output = Pipe()
                process.executableURL = executable
                process.arguments = arguments
                process.standardOutput = output
                process.standardError = FileHandle.nullDevice
                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: nil)
                    return
                }
                let timeout = DispatchWorkItem {
                    if process.isRunning { process.terminate() }
                }
                DispatchQueue.global().asyncAfter(deadline: .now() + 1.5, execute: timeout)
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                timeout.cancel()
                continuation.resume(returning: process.terminationStatus == 0 ? data : nil)
            }
        }
    }
}
