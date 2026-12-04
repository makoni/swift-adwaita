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
    /// Waits until libadwaita has opened the dialog's sheet: it does so on the
    /// second frame-clock tick after the dialog is mapped, and closing before
    /// that does nothing (libadwaita 1.5 sets the not-yet-open sheet closed).
    /// Three ticks on the dialog's own frame clock are past that point.
    @MainActor
    private func waitForSheetToOpen(_ dialog: UnsafeMutableRawPointer) {
        var ticks = 0
        do {
            let widget = Widget(borrowing: dialog)
            widget.addTickCallback {
                ticks += 1
                return ticks < 3
            }
        }
        spinMainLoop(until: { ticks >= 3 })
    }

    /// Runs `body` with GTK animations off, so closing a dialog does not wait
    /// on its animation; libadwaita finishes animations at once then.
    @MainActor
    private func withAnimationsDisabled(_ body: () -> Void) {
        guard let settings = gtk_settings_get_default() else {
            body()
            return
        }
        let object = GObjectRef(borrowing: UnsafeMutableRawPointer(settings))
        var previous = object.getProperty("gtk-enable-animations")
        var disabled = GValueRef(false)
        object.setProperty("gtk-enable-animations", value: &disabled)
        defer { object.setProperty("gtk-enable-animations", value: &previous) }
        body()
    }

    @Test("a presented dialog outlives its wrapper while shown and finalizes once closed") @MainActor
    func presentedDialogOutlivesItsWrapperUntilClosed() {
        ensureAdwInit()
        withAnimationsDisabled {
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
                waitForSheetToOpen(raw)
                adw_dialog_force_close(raw.assumingMemoryBound(to: AdwDialog.self))
            }
            // Closing may animate (libadwaita 1.5 does even on force-close), so
            // wait by time rather than by a count of main-loop iterations.
            spinMainLoop(until: { slot?.isCleared == true })
            #expect(slot?.isCleared == true, "a closed dialog nobody references must finalize")
        }
    }

    @Test("retainUntilClose no longer keeps a dialog alive forever") @MainActor
    @available(*, deprecated, message: "Exercises the deprecated retainUntilClose().")
    func retainUntilCloseDoesNotLeakADialog() {
        ensureAdwInit()
        withAnimationsDisabled {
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
                waitForSheetToOpen(raw)
                adw_dialog_force_close(raw.assumingMemoryBound(to: AdwDialog.self))
            }
            // Closing may animate (libadwaita 1.5 does even on force-close), so
            // wait by time rather than by a count of main-loop iterations.
            spinMainLoop(until: { slot?.isCleared == true })
            #expect(
                slot?.isCleared == true, "retainUntilClose used to capture the dialog in a destroy handler: a cycle")
        }
    }
}
#endif
