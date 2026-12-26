// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

import CAdwaita
import GObjectSupport

/// Handles keyboard input events.
///
/// Wraps `GtkEventControllerKey`. Provides key-press and key-release
/// signals with key codes and modifier state. Attach to a widget with
/// `addController()`.
///
/// ```swift
/// let keyController = EventControllerKey()
/// keyController.onKeyPressed { event in
///     if event.isKey(.return) {
///         print("Enter pressed")
///         return true  // stop propagation
///     }
///     return false
/// }
/// keyController.onKeyReleased { event in
///     print("Key released: \(event.keyval)")
/// }
/// entry.addController(keyController)
/// ```
@MainActor
public final class EventControllerKey: GObjectRef, EventControllerProtocol {
    /// Creates a new keyboard event controller.
    public init() {
        let ptr = gtk_event_controller_key_new()!
        super.init(raw: UnsafeMutableRawPointer(ptr))
    }

    required init(raw pointer: UnsafeMutableRawPointer) {
        super.init(raw: pointer)
    }

    /// Emitted when a key is pressed.
    ///
    /// - Parameter handler: Called on key press. Receives keyval (GDK key code), keycode, and modifier state. Return
    /// `true` to stop propagation.
    /// - Returns: A `SignalConnection` that can be used to disconnect the handler.
    @discardableResult
    public func onKeyPressed(_ handler: @escaping @MainActor (UInt32, UInt32, GdkModifierType) -> Bool)
        -> SignalConnection
    {
        SignalHelper.connectUIntUIntUIntReturnBool(self, signal: .keyPressed) { keyval, keycode, state in
            handler(keyval, keycode, GdkModifierType(rawValue: state))
        }
    }

    /// Emitted when a key is released.
    ///
    /// - Parameter handler: Called on key release. Receives keyval (GDK key code), keycode, and modifier state.
    /// - Returns: A `SignalConnection` that can be used to disconnect the handler.
    @discardableResult
    public func onKeyReleased(_ handler: @escaping @MainActor (UInt32, UInt32, GdkModifierType) -> Void)
        -> SignalConnection
    {
        SignalHelper.connectUIntUIntUInt(self, signal: .keyReleased) { keyval, keycode, state in
            handler(keyval, keycode, GdkModifierType(rawValue: state))
        }
    }

    /// Emitted when a key is pressed.
    ///
    /// - Parameter handler: Receives the key and the modifiers held with it.
    ///   Return `true` to stop propagation.
    /// - Returns: A `SignalConnection` that can be used to disconnect the handler.
    @discardableResult
    public func onKeyPressed(_ handler: @escaping @MainActor (KeyEvent) -> Bool) -> SignalConnection {
        onKeyPressed { keyval, keycode, modifiers in
            handler(KeyEvent(keyval: keyval, keycode: keycode, modifiers: modifiers))
        }
    }

    /// Emitted when a key is released.
    ///
    /// - Parameter handler: Receives the key and the modifiers held with it.
    /// - Returns: A `SignalConnection` that can be used to disconnect the handler.
    @discardableResult
    public func onKeyReleased(_ handler: @escaping @MainActor (KeyEvent) -> Void) -> SignalConnection {
        onKeyReleased { keyval, keycode, modifiers in
            handler(KeyEvent(keyval: keyval, keycode: keycode, modifiers: modifiers))
        }
    }
}

/// A key press or release, as reported by ``EventControllerKey``.
public struct KeyEvent {
    /// The GDK key value, such as `GDK_KEY_Return`. Depends on the keyboard
    /// layout and on Shift: `a` and `A` differ.
    public let keyval: UInt32
    /// The hardware code of the key.
    public let keycode: UInt32
    /// The modifiers that were held.
    public let modifiers: GdkModifierType

    /// Creates an event, for example to test a handler.
    public init(keyval: UInt32, keycode: UInt32 = 0, modifiers: GdkModifierType = GdkModifierType(rawValue: 0)) {
        self.keyval = keyval
        self.keycode = keycode
        self.modifiers = modifiers
    }

    /// The character the key types, or `nil` for a key such as Escape or F1.
    public var character: Character? {
        let scalar = gdk_keyval_to_unicode(keyval)
        guard scalar >= 0x20, scalar != 0x7F else { return nil }
        return Unicode.Scalar(scalar).map(Character.init)
    }

    /// Whether this is the given key. The case of a letter is ignored.
    public func isKey(_ key: Key) -> Bool {
        gdk_keyval_to_lower(keyval) == gdk_keyval_from_name(key.acceleratorName)
    }
}
