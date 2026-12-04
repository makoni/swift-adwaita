// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

import CAdwaita
import GObjectSupport

/// Attaches `popover` to `parent`, and detaches it again when `parent` is
/// destroyed.
///
/// A popover set as a child with `gtk_widget_set_parent` is not one its parent
/// manages: GTK containers unparent their own children when they are
/// disposed, not a popover attached to an arbitrary widget. The parent was
/// then finalized with the popover still attached ("Finalizing … but it still
/// has children left"), and the popover leaked with it.
///
/// The `destroy` handler is connected with `g_signal_connect_object`, so GLib
/// drops it if the popover goes first, and nothing keeps either side alive.
/// Attaching to the parent it already has does nothing.
@MainActor
func attachPopover(_ popover: Widget, to parent: Widget) {
    let popoverPointer = popover.widgetPointer
    let parentPointer = parent.widgetPointer
    if let current = gtk_widget_get_parent(popoverPointer) {
        if current == parentPointer { return }
        gtk_widget_unparent(popoverPointer)
    }
    gtk_widget_set_parent(popoverPointer, parentPointer)
    g_signal_connect_object(
        UnsafeMutableRawPointer(parentPointer),
        "destroy",
        unsafeBitCast(detachPopoverFromDestroyedParent, to: GCallback.self),
        UnsafeMutableRawPointer(popoverPointer),
        GConnectFlags(rawValue: 0)
    )
}

/// `destroy` handler on a popover's parent; `userData` is the popover. Does
/// nothing if the popover has moved to another parent since.
private let detachPopoverFromDestroyedParent:
    @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> Void = {
        parent, popover in
        guard let parent, let popover else { return }
        let popoverWidget = popover.assumingMemoryBound(to: GtkWidget.self)
        guard let current = gtk_widget_get_parent(popoverWidget), UnsafeMutableRawPointer(current) == parent else {
            return
        }
        gtk_widget_unparent(popoverWidget)
    }
