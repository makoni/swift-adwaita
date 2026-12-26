// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

import CAdwaita
import GObjectSupport

/// A button that retains its pressed/active state.
///
/// Wraps `GtkToggleButton`. Can be grouped with other toggle buttons using
/// ``setGroup(_:)`` to create mutually exclusive button bars.
///
/// ```swift
/// let bold = ToggleButton(label: "Bold")
/// bold.onToggled { [weak bold] in
///     guard let bold else { return }
///     print("Bold is \(bold.active ? "on" : "off")")
/// }
///
/// // Mutually exclusive group (toolbar-style)
/// let alignLeft = ToggleButton(label: "Left")
/// let alignCenter = ToggleButton(label: "Center")
/// let alignRight = ToggleButton(label: "Right")
/// alignCenter.setGroup(alignLeft)
/// alignRight.setGroup(alignLeft)
/// alignLeft.active = true
/// ```
@MainActor
public final class ToggleButton: Widget {
    override public class var gtkType: GType {
        gtk_toggle_button_get_type()
    }

    /// Creates a new toggle button.
    public init() {
        let ptr = gtk_toggle_button_new()!
        super.init(raw: UnsafeMutableRawPointer(ptr))
    }

    /// Creates a toggle button with a label.
    public init(label: String) {
        let ptr = gtk_toggle_button_new_with_label(label)!
        super.init(raw: UnsafeMutableRawPointer(ptr))
    }

    /// Creates a toggle button with a label and toggled handler.
    public convenience init(label: String, onToggled handler: @escaping @MainActor () -> Void) {
        self.init(label: label)
        onToggled(handler)
    }

    required init(raw pointer: UnsafeMutableRawPointer) {
        super.init(raw: pointer)
    }

    /// Whether the button is active (pressed).
    public var active: Bool {
        get { gtk_toggle_button_get_active(castedPointer()) != 0 }
        set { gtk_toggle_button_set_active(castedPointer(), newValue ? 1 : 0) }
    }

    /// The child widget.
    public var child: Widget? {
        get {
            guard let ptr = gtk_button_get_child(castedPointer() as UnsafeMutablePointer<GtkButton>) else { return nil }
            return Widget(borrowing: UnsafeMutableRawPointer(ptr))
        }
        set { gtk_button_set_child(castedPointer() as UnsafeMutablePointer<GtkButton>, newValue?.widgetPointer) }
    }

    /// Whether the button has a frame.
    public var hasFrame: Bool {
        get { gtk_button_get_has_frame(castedPointer() as UnsafeMutablePointer<GtkButton>) != 0 }
        set { gtk_button_set_has_frame(castedPointer() as UnsafeMutablePointer<GtkButton>, newValue ? 1 : 0) }
    }

    /// Sets the radio group by linking to another toggle button.
    public func setGroup(_ other: ToggleButton?) {
        gtk_toggle_button_set_group(castedPointer(), other.map { $0.castedPointer() })
    }

    /// Emitted when the toggle state changes.
    ///
    /// - Parameter handler: Called when the button is toggled.
    /// - Returns: A `SignalConnection` that can be used to disconnect the handler.
    @discardableResult
    public func onToggled(_ handler: @escaping @MainActor () -> Void) -> SignalConnection {
        SignalHelper.connect(self, signal: .toggled, handler: handler)
    }

    /// Calls the handler with the new state when the button changes.
    ///
    /// - Parameter handler: Receives `true` if the button is now active.
    /// - Returns: A `SignalConnection` that can be used to disconnect the handler.
    @discardableResult
    public func onToggled(_ handler: @escaping @MainActor (Bool) -> Void) -> SignalConnection {
        onToggled { [weak self] in
            guard let self else { return }
            handler(active)
        }
    }
}
