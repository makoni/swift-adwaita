// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

// Generated from Adw-1.gir, then edited by hand: do not regenerate.
import CAdwaita
import GObjectSupport

/// A list box row with a built-in switch for toggling boolean settings.
///
/// Wraps `AdwSwitchRow`. A convenience subclass of `ActionRow` that embeds a
/// toggle switch, commonly used in GNOME preferences for on/off options.
///
/// ```swift
/// let darkMode = SwitchRow(title: "Dark Mode", active: true)
/// darkMode.subtitle = "Use dark color scheme"
///
/// darkMode.onActiveChanged { isActive in
///     print("Dark mode is now: \(isActive)")
/// }
///
/// group.add(darkMode)
/// ```
/// - Since: libadwaita 1.4
@MainActor
public final class SwitchRow: ActionRow {
    override public class var gtkType: GType {
        adw_switch_row_get_type()
    }

    /// Internal raw-pointer initializer.
    required init(raw pointer: UnsafeMutableRawPointer) {
        super.init(raw: pointer)
    }

    /// Creates a new `SwitchRow` with the switch off.
    override public init() {
        let ptr = adw_switch_row_new()!
        super.init(raw: UnsafeMutableRawPointer(ptr))
    }

    /// Creates a `SwitchRow` with a title.
    public convenience init(title: String) {
        self.init()
        self.title = title
    }

    /// Creates a `SwitchRow` with a title and initial active state.
    public convenience init(title: String, active: Bool) {
        self.init()
        self.title = title
        self.active = active
    }

    /// Whether the switch is on (`true`) or off (`false`).
    /// - Since: libadwaita 1.4
    public var active: Bool {
        get { adw_switch_row_get_active(opaquePointer) != 0 }
        set { adw_switch_row_set_active(opaquePointer, newValue ? 1 : 0) }
    }

    /// Calls the handler with the new state when the switch changes.
    ///
    /// - Parameter handler: Receives `true` if the switch is now on.
    /// - Returns: A `SignalConnection` that can be used to disconnect the handler.
    @discardableResult
    public func onActiveChanged(_ handler: @escaping @MainActor (Bool) -> Void) -> SignalConnection {
        onNotify(.active) { [weak self] in
            guard let self else { return }
            handler(active)
        }
    }
}
