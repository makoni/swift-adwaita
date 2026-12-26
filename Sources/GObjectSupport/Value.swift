// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

import CAdwaita

/// Owns one `GValue` and releases what it holds.
private final class GValueStorage {
    var value = GValue()

    init(type: GType) {
        g_value_init(&value, type)
    }

    init(copying other: GValueStorage) {
        g_value_init(&value, other.value.g_type)
        g_value_copy(&other.value, &value)
    }

    deinit {
        g_value_unset(&value)
    }
}

/// Swift-friendly wrapper around `GValue` for type-safe property access.
///
/// `GValue` is GLib's generic value container. This helper provides
/// ergonomic initializers and accessors for the most common types. It owns
/// the value: a string is freed, and an object released, with the last copy.
///
/// ```swift
/// // Create typed values
/// var strVal = GValueRef("Hello")
/// var intVal = GValueRef(Int32(42))
/// var boolVal = GValueRef(true)
///
/// // Read values back
/// print(strVal.stringValue ?? "nil")  // "Hello"
/// print(intVal.intValue)              // 42
/// print(boolVal.boolValue)            // true
///
/// // Pass to GObject property APIs
/// var propValue = widget.getProperty("label")
/// print(propValue.stringValue ?? "")
/// ```
@MainActor
public struct GValueRef {
    /// Shared between copies until one of them is written to.
    private var storage: GValueStorage

    /// Creates an empty GValue of `type`, for GLib to fill in.
    init(type: GType) {
        storage = GValueStorage(type: type)
    }

    /// Creates a GValue holding a `String`.
    public init(_ value: String) {
        storage = GValueStorage(type: cadw_type_string())
        g_value_set_string(&storage.value, value)
    }

    /// Creates a GValue holding an `Int32`.
    public init(_ value: Int32) {
        storage = GValueStorage(type: cadw_type_int())
        g_value_set_int(&storage.value, value)
    }

    /// Creates a GValue holding a `UInt32`.
    public init(_ value: UInt32) {
        storage = GValueStorage(type: cadw_type_uint())
        g_value_set_uint(&storage.value, value)
    }

    /// Creates a GValue holding a `Bool`.
    public init(_ value: Bool) {
        storage = GValueStorage(type: cadw_type_boolean())
        g_value_set_boolean(&storage.value, value ? 1 : 0)
    }

    /// Creates a GValue holding a `Double`.
    public init(_ value: Double) {
        storage = GValueStorage(type: cadw_type_double())
        g_value_set_double(&storage.value, value)
    }

    /// Creates a GValue holding a `Float`.
    public init(_ value: Float) {
        storage = GValueStorage(type: cadw_type_float())
        g_value_set_float(&storage.value, value)
    }

    /// Creates a GValue holding a `Int64`.
    public init(_ value: Int64) {
        storage = GValueStorage(type: cadw_type_int64())
        g_value_set_int64(&storage.value, gint64(value))
    }

    /// Calls a closure with a pointer to the underlying `GValue`.
    ///
    /// The value stays owned by this wrapper: copy it with `g_value_copy` to
    /// keep it longer than the call.
    public mutating func withUnsafePointer<R>(_ body: (UnsafePointer<GValue>) -> R) -> R {
        Swift.withUnsafePointer(to: &storage.value, body)
    }

    /// Calls a closure with a mutable pointer to the underlying `GValue`.
    public mutating func withUnsafeMutablePointer<R>(_ body: (UnsafeMutablePointer<GValue>) -> R) -> R {
        if !isKnownUniquelyReferenced(&storage) {
            storage = GValueStorage(copying: storage)
        }
        return Swift.withUnsafeMutablePointer(to: &storage.value, body)
    }

    // MARK: - Getters

    /// Gets the stored `String` value, or `nil` if not a string.
    public var stringValue: String? {
        mutating get {
            guard cadw_value_holds_string(&storage.value) != 0 else { return nil }
            return g_value_get_string(&storage.value).map { String(cString: $0) }
        }
    }

    /// Gets the stored `Int32` value.
    public var intValue: Int32 {
        mutating get { g_value_get_int(&storage.value) }
    }

    /// Gets the stored `UInt32` value.
    public var uintValue: UInt32 {
        mutating get { g_value_get_uint(&storage.value) }
    }

    /// Gets the stored `Bool` value.
    public var boolValue: Bool {
        mutating get { g_value_get_boolean(&storage.value) != 0 }
    }

    /// Gets the stored `Double` value.
    public var doubleValue: Double {
        mutating get { g_value_get_double(&storage.value) }
    }

    /// Gets the stored `Float` value.
    public var floatValue: Float {
        mutating get { g_value_get_float(&storage.value) }
    }
}

// MARK: - GObject property access

public extension GObjectRef {
    /// Gets a GObject property by name, as a value of the property's own
    /// type: read it with the accessor that matches (`stringValue` for a
    /// string property, `boolValue` for a boolean, …).
    func getProperty(_ name: String) -> GValueRef {
        // GLib copies a property only into a GValue of its own type; any
        // other type is a CRITICAL and leaves the value at its default. An
        // unknown name gets an int value, and GLib's own warning for it.
        let objectClass = UnsafeMutableRawPointer(gobjectPointer.pointee.g_type_instance.g_class)
            .assumingMemoryBound(to: GObjectClass.self)
        var gvalue =
            g_object_class_find_property(objectClass, name).map { GValueRef(type: $0.pointee.value_type) }
            ?? GValueRef(Int32(0))
        gvalue.withUnsafeMutablePointer { ptr in
            g_object_get_property(gobjectPointer, name, ptr)
        }
        return gvalue
    }

    /// Sets a GObject property by name.
    func setProperty(_ name: String, value: inout GValueRef) {
        value.withUnsafePointer { ptr in
            g_object_set_property(gobjectPointer, name, ptr)
        }
    }
}
