// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

import CAdwaita
import GObjectSupport

/// A list model that stores GObjects, backed by `GListStore`.
///
/// Use with ``ListView`` and a ``SignalListItemFactory`` for virtualized,
/// high-performance scrollable lists. An item can hold any Swift value, which
/// stays with it when the list is sorted or filtered:
///
/// ```swift
/// let store = ListStore()
/// store.append(value: "First")
/// store.append(value: "Second")
///
/// let factory = SignalListItemFactory()
/// factory.onSetup { $0.child = Label("") }
/// factory.onBind { listItem in
///     listItem.child?.tryCast(Label.self)?.text = listItem.value(as: String.self) ?? ""
/// }
/// ```
///
/// Or keep the data in a parallel Swift array, append one placeholder for each
/// element, and look the element up by position in `onBind`.
@MainActor
public final class ListStore: GObjectRef, ListModelConvertible {

    /// Creates an empty `GListStore` for `GObject` items.
    public init() {
        let ptr = g_list_store_new(cadw_type_object())
        super.init(raw: UnsafeMutableRawPointer(ptr!))
    }

    required init(raw pointer: UnsafeMutableRawPointer) {
        super.init(raw: pointer)
    }

    // MARK: - Convenience: proxy objects

    /// Appends a new bare `GObject` as a placeholder item.
    ///
    /// Use this when your real data lives in a Swift array — the store only
    /// needs to hold one object per item so `ListView` knows the count.
    public func appendPlaceholder() {
        let obj = cadw_object_new(cadw_type_object())!
        g_list_store_append(opaquePointer, obj)
        g_object_unref(obj)
    }

    /// Inserts a new placeholder at the given position.
    public func insertPlaceholder(at position: Int) {
        let obj = cadw_object_new(cadw_type_object())!
        g_list_store_insert(opaquePointer, UInt32(position), obj)
        g_object_unref(obj)
    }

    // MARK: - Swift values

    /// Appends an item that holds the given value.
    ///
    /// Read it back with ``value(at:as:)``, ``ListItem/value(as:)`` or
    /// ``GObjectRef/storedValue(as:)``.
    public func append<T>(value: T) {
        append(GObjectRef.holding(value))
    }

    /// Inserts an item that holds the given value.
    public func insert<T>(value: T, at position: Int) {
        insert(GObjectRef.holding(value), at: position)
    }

    /// The value held by the item at the given position, or `nil` if there is no
    /// such item, it holds no value, or the value is of another type.
    public func value<T>(at position: Int, as type: T.Type = T.self) -> T? {
        guard position >= 0 else { return nil }
        return item(at: position)?.storedValue(as: type)
    }

    // MARK: - Direct GObject operations

    /// Appends an existing GObject to the store.
    public func append(_ item: GObjectRef) {
        g_list_store_append(opaquePointer, gpointer(item.pointer))
    }

    /// Inserts an existing GObject at the given position.
    public func insert(_ item: GObjectRef, at position: Int) {
        g_list_store_insert(opaquePointer, UInt32(position), gpointer(item.pointer))
    }

    // MARK: - Removal

    /// Removes the item at the given position.
    public func remove(at position: Int) {
        g_list_store_remove(opaquePointer, UInt32(position))
    }

    /// Removes all items from the store.
    public func removeAll() {
        g_list_store_remove_all(opaquePointer)
    }

    // MARK: - Query

    /// The number of items in the store.
    public var count: Int {
        Int(g_list_model_get_n_items(opaquePointer))
    }

    /// Returns the item at the given position as a `GObjectRef`, or nil.
    ///
    /// The returned object has an extra reference (transfer full).
    public func item(at position: Int) -> GObjectRef? {
        guard let ptr = g_list_model_get_item(opaquePointer, UInt32(position)) else {
            return nil
        }
        // g_list_model_get_item returns transfer-full, so we take ownership via raw:
        return GObjectRef(raw: UnsafeMutableRawPointer(ptr))
    }

}

// MARK: - Values held by objects

private final class StoredValue {
    let value: Any
    init(_ value: Any) { self.value = value }
}

private let storedValueKey = "swift-adwaita-value"

extension GObjectRef {
    /// Creates a bare `GObject` that holds a Swift value, for use in a list model.
    ///
    /// Not an initializer: subclasses would inherit it, and it would compete with
    /// theirs that take a trailing closure.
    public static func holding<T>(_ value: T) -> GObjectRef {
        let object = cadw_object_new(cadw_type_object())!
        g_object_set_data_full(
            object.assumingMemoryBound(to: GObject.self),
            storedValueKey,
            Unmanaged.passRetained(StoredValue(value) as AnyObject).toOpaque(),
            // The last reference may go on any thread: release the value on the
            // main loop, where the rest of the app uses it.
            { scheduleDeferredBoxRelease($0) }
        )
        return GObjectRef(raw: object)
    }

    /// The value given to ``holding(_:)``, or `nil` if the object holds none or
    /// it is of another type.
    public func storedValue<T>(as type: T.Type = T.self) -> T? {
        guard let data = g_object_get_data(pointer.assumingMemoryBound(to: GObject.self), storedValueKey) else {
            return nil
        }
        return (Unmanaged<AnyObject>.fromOpaque(data).takeUnretainedValue() as? StoredValue)?.value as? T
    }
}
