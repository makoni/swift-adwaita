// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

// No macOS mirror: it drives the pointer of an X server.
#if !os(macOS)
import Foundation
import Testing

/// Drag and drop with a real pointer. The checks themselves are in the DragProbe
/// executable, next to the test binary.
///
/// It gets an X server of its own, so running the tests never moves the pointer
/// of the session you work in.
@Suite(.serialized)
struct DragAndDropTests {
    /// Xvfb and libXtst are only needed here. CI has to have them; elsewhere the
    /// test is skipped without them.
    private static let canRun: Bool = {
        if ProcessInfo.processInfo.environment["CI"] != nil { return true }
        guard xvfb != nil, let library = dlopen("libXtst.so.6", RTLD_NOW) else { return false }
        dlclose(library)
        return true
    }()

    private static let xvfb = (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin")
        .split(separator: ":")
        .map { "\($0)/Xvfb" }
        .first { FileManager.default.isExecutableFile(atPath: $0) }

    @Test(.enabled(if: canRun, "needs Xvfb and libXtst (xvfb and libxtst6 on Ubuntu)"))
    func dragsWithARealPointer() throws {
        let probe = URL(fileURLWithPath: CommandLine.arguments[0])
            .resolvingSymlinksInPath()
            .deletingLastPathComponent()
            .appendingPathComponent("DragProbe")
        try #require(FileManager.default.isExecutableFile(atPath: probe.path), "no probe at \(probe.path)")

        // Xvfb picks a free display, writes its number to its output, and stops
        // when the probe disconnects.
        let server = Process()
        server.executableURL = URL(fileURLWithPath: try #require(Self.xvfb, "Xvfb is not installed"))
        server.arguments = ["-displayfd", "1", "-terminate", "-screen", "0", "1000x800x24", "-nolisten", "tcp"]
        let number = Pipe()
        server.standardOutput = number
        server.standardError = FileHandle.nullDevice
        try server.run()
        defer {
            // In case the probe never connected. Not terminate(): the server
            // inherits a signal mask that blocks SIGTERM from the test's thread.
            for _ in 0 ..< 100 where server.isRunning { usleep(10_000) }
            if server.isRunning { kill(server.processIdentifier, SIGKILL) }
        }
        let display = String(decoding: number.fileHandleForReading.availableData, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        try #require(Int(display) != nil, "Xvfb did not start")

        let process = Process()
        process.executableURL = probe
        var environment = ProcessInfo.processInfo.environment
        environment["DISPLAY"] = ":\(display)"
        environment["GDK_BACKEND"] = "x11"
        environment["GSK_RENDERER"] = "cairo"
        for name in ["WAYLAND_DISPLAY", "XAUTHORITY"] { environment[name] = nil }
        process.environment = environment
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let report = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()

        #expect(process.terminationStatus == 0, "\(report)")
        #expect(report.contains("ok the source can be dragged again"), "\(report)")
        #expect(!report.contains("FAILED"), "\(report)")
    }
}
#endif
