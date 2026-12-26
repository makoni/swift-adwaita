// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

import CAdwaita
import Dispatch
import Foundation

public extension GBindingFlags {
    static let bidirectional = Self(rawValue: 1 << 0)
    static let syncCreate = Self(rawValue: 1 << 1)

    /// Combines binding flags: `.bidirectional | .syncCreate`.
    ///
    /// Not every toolchain imports `GBindingFlags` as an `OptionSet`
    /// (Swift 6.3 doesn't), so an array literal like
    /// `[.bidirectional, .syncCreate]` is not portable; this is.
    static func | (lhs: Self, rhs: Self) -> Self {
        Self(rawValue: lhs.rawValue | rhs.rawValue)
    }
}

/// Toggle-reference state of the one wrapper that represents a GObject.
///
/// The wrapper holds a toggle reference instead of a normal one. While anything
/// else also references the object (a parent widget, a list model, GTK's
/// toplevel list…) GLib reports "not the last reference" and the wrapper keeps
/// itself alive; once the toggle reference is the only one left it lets go, so
/// the wrapper — and with it the object — lives only as long as Swift needs it.
final class GObjectToggleState: @unchecked Sendable {
    private unowned(unsafe) let wrapper: GObjectRef
    private let object: UnsafeMutablePointer<GObject>
    private var isStrong: Int32 = 0
    /// Cleared by the wrapper's deinit. Only used on the main actor.
    private var isWrapperAlive = true

    init(wrapper: GObjectRef, object: UnsafeMutablePointer<GObject>) {
        self.wrapper = wrapper
        self.object = object
    }

    /// Something else references the object again: the wrapper keeps itself
    /// alive. Notifications can arrive on any thread.
    func otherReferenceAdded() {
        if g_atomic_int_compare_and_exchange(&isStrong, 0, 1) != 0 {
            _ = Unmanaged.passUnretained(wrapper).retain()
        }
    }

    /// GLib reported the toggle reference to be the last one.
    ///
    /// GLib changes the count first and notifies after that, so by now the
    /// report may be out of date: another thread drops its reference, the main
    /// thread takes one, and only then does the first one's notification run.
    /// Letting go on such a report would free the wrapper, and any Swift state
    /// on it, of an object still in use. So the main thread decides, by the
    /// count it finds; other threads leave the decision to its GLib loop.
    ///
    /// Deferring also keeps the wrapper's deinit off a thread that is exiting.
    /// It hops to the main actor through libdispatch, which at that point is
    /// freeing the thread's caches and would free the hop's memory twice. GTK
    /// drops references there: a thread's GL context lives in thread-local
    /// storage, and its last reference to the display goes with the thread.
    func lastReferenceReported() {
        if Self.isOnMainActor {
            letGoIfUnreferenced()
            return
        }
        g_idle_add_full(
            G_PRIORITY_DEFAULT_IDLE,
            { data in
                guard let data else { return 0 }
                let state = Unmanaged<GObjectToggleState>.fromOpaque(data).takeRetainedValue()
                state.letGoIfUnreferenced()
                return 0  // G_SOURCE_REMOVE
            },
            Unmanaged.passRetained(self).toOpaque(),
            nil
        )
    }

    func wrapperIsGone() {
        isWrapperAlive = false
    }

    private func letGoIfUnreferenced() {
        guard isWrapperAlive, cadw_object_ref_count(object) == 1,
            g_atomic_int_compare_and_exchange(&isStrong, 1, 0) != 0
        else { return }
        // May run the wrapper's deinit.
        Unmanaged.passUnretained(wrapper).release()
    }

    /// The main thread, or whichever thread is running the main queue: under
    /// Swift Testing on Linux those are pool threads, which come and go.
    private static var isOnMainActor: Bool {
        if Thread.isMainThread { return true }
        return DispatchQueue.getSpecific(key: mainQueueKey) != nil
    }

    private static let mainQueueKey: DispatchSpecificKey<Void> = {
        let key = DispatchSpecificKey<Void>()
        DispatchQueue.main.setSpecific(key: key, value: ())
        return key
    }()
}

/// qdata key marking that a GObject already has its toggle-ref wrapper.
///
/// `g_quark_from_string`, not `_from_static_string`: GLib keeps the string
/// it is given for the life of the process, and the C string Swift passes
/// for a literal is a temporary buffer freed as soon as the call returns.
/// Every later lookup of a key by name (`g_object_get_data` and the like)
/// then read freed memory.
private let toggleWrapperQuark = g_quark_from_string("swift-adwaita-toggle-wrapper")

/// Base class for all GObject-derived Swift wrappers.
///
/// Manages the GObject reference count via Swift's ARC. When a ``GObjectRef``
/// is created it sinks any floating reference (for `GInitiallyUnowned`
/// subclasses such as all GTK widgets) and takes ownership. When the Swift
/// object is deallocated the GObject reference is released.
///
/// The first wrapper created for a GObject also stays alive for as long as
/// anything else references the object — e.g. a widget's parent. So a widget
/// built in a local scope and added to a container keeps its wrapper (and any
/// Swift state on it), and `[weak widget]` captures in signal handlers remain
/// valid while the widget is on screen. Capture widgets weakly in handlers
/// that the widget itself (or one of its descendants) owns; a strong capture
/// there is a reference cycle that keeps the whole subtree alive forever.
///
/// ```swift
/// // All widget classes inherit from GObjectRef.
/// // Typically you use concrete subclasses like Button, Label, etc.
/// let button = Button(label: "OK")
///
/// // Bind a source property to a target property
/// sourceObject.bind(.active, to: targetObject, property: .sensitive)
///
/// // Access the underlying pointer for C interop
/// let raw: UnsafeMutablePointer<GtkButton> = button.castedPointer()
/// ```
@MainActor
open class GObjectRef {
    /// Raw pointer to the underlying GObject.
    /// Marked `nonisolated(unsafe)` because `g_object_ref`/`g_object_unref`
    /// are thread-safe (atomic ref counting), and we need access from `deinit`.
    public nonisolated(unsafe) let pointer: UnsafeMutableRawPointer
    /// Set when this wrapper holds the object's toggle reference.
    nonisolated(unsafe) private(set) var toggleState: Unmanaged<GObjectToggleState>?

    /// Takes ownership of a newly-created or transferred GObject.
    ///
    /// If the object has a floating reference (common for widgets created with
    /// `_new()` functions), it is sunk so this wrapper owns exactly one strong
    /// reference.
    public required init(raw pointer: UnsafeMutableRawPointer) {
        self.pointer = pointer
        // Sink floating reference if present (GInitiallyUnowned subclasses)
        if g_object_is_floating(pointer) != 0 {
            g_object_ref_sink(pointer)
        }
        let object = pointer.assumingMemoryBound(to: GObject.self)

        // The first wrapper of an object trades its reference for a toggle
        // reference; any later wrappers keep a plain one (GLib only reports
        // toggles while there is exactly one toggle reference).
        guard g_object_get_qdata(object, toggleWrapperQuark) == nil else { return }
        let state = Unmanaged.passRetained(GObjectToggleState(wrapper: self, object: object))
        toggleState = state
        g_object_set_qdata(object, toggleWrapperQuark, Unmanaged.passUnretained(self).toOpaque())
        g_object_add_toggle_ref(object, gobjectToggleNotify, state.toOpaque())
        // Assume someone else references the object too; if our own reference
        // was the only other one, dropping it below reports "last reference"
        // and the wrapper goes back to being owned by Swift alone.
        state.takeUnretainedValue().otherReferenceAdded()
        g_object_unref(pointer)
    }

    /// Borrows a reference to an existing GObject by adding a new strong ref.
    ///
    /// This is a convenience initializer so all subclasses inherit it
    /// automatically — enabling `Widget.cast(_:)` to create typed wrappers.
    public convenience init(borrowing pointer: UnsafeMutableRawPointer) {
        g_object_ref(pointer)
        self.init(raw: pointer)
    }

    isolated deinit {
        // The wrapper owns a reference, so the object is still there, even if
        // it has been disposed.
        guard let toggleState else {
            g_object_unref(pointer)
            return
        }
        toggleState.takeUnretainedValue().wrapperIsGone()
        let object = pointer.assumingMemoryBound(to: GObject.self)
        g_object_set_qdata(object, toggleWrapperQuark, nil)
        g_object_remove_toggle_ref(object, gobjectToggleNotify, toggleState.toOpaque())
        toggleState.release()
    }

    /// Returns the raw pointer cast to a typed GObject subtype pointer.
    public func castedPointer<T>() -> UnsafeMutablePointer<T> {
        pointer.assumingMemoryBound(to: T.self)
    }

    /// Returns the raw pointer as a `GObject` pointer.
    public var gobjectPointer: UnsafeMutablePointer<GObject> {
        castedPointer()
    }

    /// Returns the raw pointer as an `OpaquePointer`.
    /// Used for GObject final types whose struct is not publicly defined.
    public var opaquePointer: OpaquePointer {
        OpaquePointer(pointer)
    }

    /// Whether two wrappers refer to the same underlying GObject.
    ///
    /// Use this instead of `===` (which compares Swift class identity) when
    /// the same GObject may be referenced through multiple Swift wrappers —
    /// e.g. a widget returned by a parent lookup vs. one held in a property.
    public func isSame(as other: GObjectRef?) -> Bool {
        guard let other else { return false }
        return pointer == other.pointer
    }

    /// Whether this object's class has the property.
    public func hasProperty(_ property: PropertyName) -> Bool {
        let objectClass = UnsafeMutableRawPointer(gobjectPointer.pointee.g_type_instance.g_class)
            .assumingMemoryBound(to: GObjectClass.self)
        return g_object_class_find_property(objectClass, property.name) != nil
    }

    /// Observes changes to any GObject property by name.
    ///
    /// This is the generic way to react to property changes. Many widgets
    /// provide dedicated convenience methods (e.g. `Switch.onActiveChanged`),
    /// but you can use this for any property.
    ///
    /// ```swift
    /// entry.onNotify(.text) { [weak entry] in
    ///     guard let entry else { return }
    ///     print("Text changed to: \(entry.text)")
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - property: The property to observe.
    ///   - handler: Called when the property value changes.
    /// - Returns: A `SignalConnection` that can be used to disconnect the handler.
    @discardableResult
    public func onNotify(_ property: PropertyName, handler: @escaping @MainActor () -> Void) -> SignalConnection {
        SignalHelper.onNotify(self, property: property, handler: handler)
    }

    /// Binds a property of this object to a property of another object.
    ///
    /// When the source property changes, the target property is updated automatically.
    ///
    /// - Parameters:
    ///   - sourceProperty: The name of the property on this object.
    ///   - target: The target object.
    ///   - targetProperty: The name of the property on the target object.
    ///   - flags: Binding flags. Defaults to `.syncCreate` (sync on creation + one-way).
    /// - Returns: The binding, which can be used to unbind later.
    /// - Precondition: Both properties exist, and GLib can bind them.
    @discardableResult
    public func bind(
        _ sourceProperty: PropertyName,
        to target: GObjectRef,
        property targetProperty: PropertyName,
        flags: GBindingFlags = .syncCreate
    ) -> OpaquePointer {
        let binding: OpaquePointer? = g_object_bind_property(
            pointer,
            sourceProperty.name,
            target.pointer,
            targetProperty.name,
            flags
        )
        guard let binding else {
            func describe(_ object: GObjectRef, _ property: PropertyName) -> String {
                let type = g_type_name_from_instance(object.pointer.assumingMemoryBound(to: GTypeInstance.self))
                return "\(type.map { String(cString: $0) } ?? "?").\(property.name)"
            }
            preconditionFailure(
                "Cannot bind \(describe(self, sourceProperty)) to \(describe(target, targetProperty)): "
                    + "check that both properties exist")
        }
        return binding
    }
}

private let gobjectToggleNotify:
    @convention(c) (UnsafeMutableRawPointer?, UnsafeMutablePointer<GObject>?, gboolean) -> Void = {
        data, _, isLastRef in
        guard let data else { return }
        let state = Unmanaged<GObjectToggleState>.fromOpaque(data).takeUnretainedValue()
        if isLastRef != 0 {
            state.lastReferenceReported()
        } else {
            state.otherReferenceAdded()
        }
    }
