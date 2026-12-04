// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

#if !os(macOS)
import Testing
@testable import Adwaita
import CAdwaita

/// A dialog's lifetime under the toggle-reference wrappers: GTK's dialog host
/// holds a presented dialog, which keeps its wrapper alive with it, and lets
/// go when the dialog closes. Nothing has to pin it from Swift
/// (swift-adwaita#7).
///
/// These spin the GLib main loop, so they have no XCTest mirror (see
/// CONTRIBUTING.md).
@Suite(.serialized)
struct DialogOwnershipTests {
    @Test("a presented dialog outlives its wrapper while shown and finalizes once closed") @MainActor
    func presentedDialogOutlivesItsWrapperUntilClosed() {
        ensureAdwInit()
        let window = Window()
        defer { window.destroy() }
        window.present()
        var slot: WeakPointerSlot?
        var raw: UnsafeMutableRawPointer?
        do {
            let dialog = Dialog()
            dialog.child = Label("Shown")
            raw = dialog.pointer
            slot = WeakPointerSlot(watching: dialog.gobjectPointer)
            dialog.present(window)
        }
        spinMainLoop()
        #expect(slot?.isCleared == false, "the dialog host holds a presented dialog")

        if let raw {
            adw_dialog_force_close(raw.assumingMemoryBound(to: AdwDialog.self))
        }
        // Closing may animate (libadwaita 1.5 does even on force-close), so
        // wait by time rather than by a count of main-loop iterations.
        spinMainLoop(until: { slot?.isCleared == true })
        #expect(slot?.isCleared == true, "a closed dialog nobody references must finalize")
    }

    @Test("retainUntilClose no longer keeps a dialog alive forever") @MainActor
    @available(*, deprecated, message: "Exercises the deprecated retainUntilClose().")
    func retainUntilCloseDoesNotLeakADialog() {
        ensureAdwInit()
        let window = Window()
        defer { window.destroy() }
        window.present()
        var slot: WeakPointerSlot?
        var raw: UnsafeMutableRawPointer?
        do {
            let dialog = Dialog()
            raw = dialog.pointer
            slot = WeakPointerSlot(watching: dialog.gobjectPointer)
            dialog.retainUntilClose()
            dialog.present(window)
        }
        spinMainLoop()
        if let raw {
            adw_dialog_force_close(raw.assumingMemoryBound(to: AdwDialog.self))
        }
        // Closing may animate (libadwaita 1.5 does even on force-close), so
        // wait by time rather than by a count of main-loop iterations.
        spinMainLoop(until: { slot?.isCleared == true })
        #expect(slot?.isCleared == true, "retainUntilClose used to capture the dialog in a destroy handler: a cycle")
    }
}
#endif
