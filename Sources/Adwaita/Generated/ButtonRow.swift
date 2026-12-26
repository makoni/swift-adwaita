// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

// Generated from Adw-1.gir, then edited by hand: do not regenerate.
import CAdwaita
import GObjectSupport

/// A clickable row that looks like a button inside a list box.
///
/// Wraps `AdwButtonRow`. A `PreferencesRow` subclass styled to look and
/// behave like a button. Ideal for action items in preference panels, such
/// as "Reset Settings" or "Export Data".
///
/// ```swift
/// let row = ButtonRow()
/// row.title = "Reset All Settings"
/// row.startIconName = "edit-clear-symbolic"
///
/// row.onActivated {
///     print("Settings reset")
/// }
///
/// listBox.append(row)
/// ```
///
/// - Key properties:
///   - ``startIconName``: An icon displayed at the leading edge of the row.
///   - ``endIconName``: An icon displayed at the trailing edge of the row.
/// - Key methods:
///   - ``onActivated(_:)``: Connects a handler called when the row is activated.
/// - Since: libadwaita 1.6
@MainActor
public final class ButtonRow: PreferencesRow {
    override public class var gtkType: GType {
        // adw_button_row_get_type() is a libadwaita 1.6+ symbol absent from the baseline (1.5)
        // headers, so resolve the type by name at runtime instead of linking
        // the symbol. Returns G_TYPE_INVALID (0) on older runtimes / before the
        // first instance registers the type — fine, since a tryCast/isInstance
        // only matters once an instance of this 1.6+ widget actually exists.
        g_type_from_name("AdwButtonRow")
    }

    /// Internal raw-pointer initializer.
    required init(raw pointer: UnsafeMutableRawPointer) {
        super.init(raw: pointer)
    }

    /// Creates a new `ButtonRow`.
    ///
    /// - Note: Requires libadwaita 1.6+. Without it, as ``isAvailable`` tells,
    ///   this is a plain row whose icons can't be set.
    override public init() {
        let ptr = (Self.isAvailable ? adw_button_row_new() : nil) ?? adw_preferences_row_new()
        super.init(raw: UnsafeMutableRawPointer(ptr!))
    }

    /// Whether `ButtonRow` is available: both the installed libadwaita and the one
    /// the app was built with are 1.6 or newer.
    public static var isAvailable: Bool {
        AdwaitaVersion.supports(1, 6)
    }

    /// The icon name displayed at the trailing edge of the row.
    /// - Since: libadwaita 1.6
    public var endIconName: String? {
        get {
            guard Self.isAvailable else { return nil }
            return adw_button_row_get_end_icon_name(opaquePointer).map { String(cString: $0) }
        }
        set {
            guard Self.isAvailable else { return }
            adw_button_row_set_end_icon_name(opaquePointer, newValue)
        }
    }

    /// The icon name displayed at the leading edge of the row.
    /// - Since: libadwaita 1.6
    public var startIconName: String? {
        get {
            guard Self.isAvailable else { return nil }
            return adw_button_row_get_start_icon_name(opaquePointer).map { String(cString: $0) }
        }
        set {
            guard Self.isAvailable else { return }
            adw_button_row_set_start_icon_name(opaquePointer, newValue)
        }
    }

    /// Emitted when the row is clicked or activated via keyboard.
    @discardableResult
    public func onActivated(_ handler: @escaping @MainActor () -> Void) -> SignalConnection {
        SignalHelper.connect(self, signal: .activated, handler: handler)
    }
}
