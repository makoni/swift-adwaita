// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

import CAdwaita

/// Schedules the release of a retained closure box on the next GLib main loop iteration.
///
/// This uses `g_idle_add` rather than `Task { @MainActor }` because it also has
/// to work in a GLib main loop that does not serve the main actor (see
/// ``MainContext/serveMainActor()``), and from a thread that is exiting.
public func scheduleDeferredBoxRelease(_ userData: UnsafeMutableRawPointer?) {
    guard let userData else { return }
    g_idle_add_full(
        G_PRIORITY_DEFAULT_IDLE,
        { pointer -> gboolean in
            guard let pointer else { return 0 }
            Unmanaged<AnyObject>.fromOpaque(pointer).release()
            return 0
        },
        userData,
        nil
    )
}

public func deferredBoxDestroyNotify(_ userData: UnsafeMutableRawPointer?, _: UnsafeMutableRawPointer?) {
    scheduleDeferredBoxRelease(userData)
}
