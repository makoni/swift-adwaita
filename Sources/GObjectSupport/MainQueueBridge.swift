// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

import CAdwaita
import Dispatch
import Foundation

/// Runs the main dispatch queue, and with it Swift's main actor, from the GLib
/// main loop.
///
/// On Linux nothing but `dispatchMain()` or a Foundation run loop drains that
/// queue, and a GTK app runs neither. libdispatch has an entry point for
/// embedding the queue in a foreign run loop, the one CoreFoundation's own run
/// loop uses: an eventfd that becomes readable when there is work, and a
/// function that performs it. On macOS GTK already runs the Cocoa event loop,
/// which drains the queue.
@MainActor
enum MainQueueBridge {
    private static var isInstalled = false

    static func installIfNeeded() {
        #if os(Linux)
        // libdispatch insists on the main thread. Elsewhere, as under Swift
        // Testing, something else is draining the queue anyway.
        guard !isInstalled, Thread.isMainThread else { return }
        let handle = cadw_dispatch_main_queue_handle()
        guard handle >= 0 else { return }
        isInstalled = true

        g_unix_fd_add_full(
            G_PRIORITY_DEFAULT,
            handle,
            G_IO_IN,
            { handle, _, _ in
                // Read the counter first: left as it is, the descriptor stays
                // readable and the loop spins.
                var count: UInt64 = 0
                _ = read(handle, &count, MemoryLayout<UInt64>.size)
                cadw_dispatch_main_queue_drain()
                return 1  // G_SOURCE_CONTINUE
            },
            nil,
            nil
        )
        #endif
    }
}
