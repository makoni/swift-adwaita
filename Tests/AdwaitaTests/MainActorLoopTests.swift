// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

// No macOS mirror: the probe opens an application, which needs a GUI session.
#if !os(macOS)
import Foundation
import Testing

/// Swift concurrency inside a running `Application`. The checks themselves are
/// in the MainLoopProbe executable, next to the test binary.
@Suite(.serialized)
struct MainActorLoopTests {
    @Test func mainActorRunsInsideApplicationRun() throws {
        let probe = URL(fileURLWithPath: CommandLine.arguments[0])
            .resolvingSymlinksInPath()
            .deletingLastPathComponent()
            .appendingPathComponent("MainLoopProbe")
        try #require(FileManager.default.isExecutableFile(atPath: probe.path), "no probe at \(probe.path)")

        let process = Process()
        process.executableURL = probe
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let report = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()

        #expect(process.terminationStatus == 0, "\(report)")
        #expect(report.contains("a main-actor task runs on the main thread"), "\(report)")
        #expect(!report.contains("FAILED"), "\(report)")
    }
}
#endif
