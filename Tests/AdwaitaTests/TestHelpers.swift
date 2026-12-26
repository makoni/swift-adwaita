// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

import CAdwaita
import Foundation
import Testing

@testable import Adwaita
@testable import GObjectSupport

/// Helper to verify subclass relationships at runtime.
///
/// Named `isAdwSubclass` rather than the obvious `isSubclass` to avoid
/// shadowing `NSObject.isSubclass(of:)` inside `XCTestCase` subclasses.
@MainActor
func isAdwSubclass<Sub: AnyObject, Super: AnyObject>(_: Sub.Type, of _: Super.Type) -> Bool {
    Sub.self is Super.Type
}

/// The GType name of the object a wrapper holds, e.g. `"GtkGrid"`: what a
/// creation test checks, where comparing the (non-optional) pointer with
/// `nil` checks nothing.
@MainActor
func gTypeName(of object: GObjectRef) -> String {
    gTypeName(ofInstance: object.pointer)
}

/// A mutable flag a `@Sendable` callback can read after the test changes it
/// (a captured `var` would be "mutated after capture"). GTK calls such
/// callbacks on the main thread, synchronously.
final class TestFlag: @unchecked Sendable {
    var value: Bool
    init(_ value: Bool) { self.value = value }
}

/// Reads a string GObject property, for properties a wrapper only writes.
@MainActor
func stringProperty(_ object: GObjectRef, _ name: String) -> String? {
    var value = GValueRef("")
    value.withUnsafeMutablePointer { g_object_get_property(object.gobjectPointer, name, $0) }
    return value.stringValue
}

/// Reads a boolean GObject property, for properties a wrapper only writes.
@MainActor
func boolProperty(_ object: GObjectRef, _ name: String) -> Bool {
    var value = GValueRef(false)
    value.withUnsafeMutablePointer { g_object_get_property(object.gobjectPointer, name, $0) }
    return value.boolValue
}

/// The GType of the object a wrapper holds.
@MainActor
func gTypeOf(_ object: GObjectRef) -> GType {
    object.pointer.assumingMemoryBound(to: GTypeInstance.self).pointee.g_class.pointee.g_type
}

/// The GType name of the instance behind a C pointer (a model or selection
/// pointer a wrapper exposes).
func gTypeName(ofInstance pointer: UnsafeMutableRawPointer) -> String {
    guard let name = g_type_name_from_instance(pointer.assumingMemoryBound(to: GTypeInstance.self)) else {
        return ""
    }
    return String(cString: name)
}

func gTypeName(ofInstance pointer: OpaquePointer) -> String {
    gTypeName(ofInstance: UnsafeMutableRawPointer(pointer))
}

/// Emits a signal the way GTK does, with `arguments` in the signal's own
/// types, so the connected trampoline runs with the real C signature.
/// Connecting alone never exercises it.
@MainActor
@discardableResult
func emitSignal(_ object: GObjectRef, _ name: String, _ arguments: [GValueRef] = [], returning: GType? = nil) -> Bool {
    let type = gTypeOf(object)
    var values = [GValue()]
    g_value_init(&values[0], type)
    g_value_set_object(&values[0], object.pointer)
    for argument in arguments {
        var argument = argument
        values.append(argument.withUnsafePointer { $0.pointee })
    }
    defer { g_value_unset(&values[0]) }
    let id = g_signal_lookup(name, type)
    // `values` borrows what the arguments own.
    defer { withExtendedLifetime(arguments) {} }
    precondition(id != 0, "\(gTypeName(of: object)) has no signal \(name)")
    guard let returning else {
        g_signal_emitv(values, id, 0, nil)
        return true
    }
    var result = GValue()
    g_value_init(&result, returning)
    g_signal_emitv(values, id, 0, &result)
    return g_value_get_boolean(&result) != 0
}

/// Gives a widget outside any window a size, as its parent would.
@MainActor
func allocate(_ widget: Widget, width: Int, height: Int) {
    gtk_widget_measure(widget.widgetPointer, GTK_ORIENTATION_HORIZONTAL, -1, nil, nil, nil, nil)
    gtk_widget_measure(widget.widgetPointer, GTK_ORIENTATION_VERTICAL, Int32(width), nil, nil, nil, nil)
    gtk_widget_allocate(widget.widgetPointer, Int32(width), Int32(height), -1, nil)
}

// MARK: - GLib warning capture

/// Warnings and criticals GLib logged while ``recordingGLibWarnings(_:)`` ran.
/// GLib allows one log writer per process, and the library owns it
/// (`MainContext.silenceSpuriousScrollbarWarnings()`), so this observes that
/// writer rather than installing a second one, which would abort the
/// process. It records only while a capture is open; it may be called from
/// any thread.
private nonisolated(unsafe) var glibWarningCapture = (active: false, installed: false, messages: [String]())
private let glibWarningCaptureLock = NSLock()

private let glibWarningRecordingWriter: GLogWriterFunc = { level, fields, nFields, _ in
    // G_LOG_LEVEL_CRITICAL (1 << 3) and G_LOG_LEVEL_WARNING (1 << 4), by value:
    // GLib 2.88 marks GLogLevelFlags a flag enum, which changes the import.
    let isWarning = UInt32(truncatingIfNeeded: level.rawValue) & (1 << 3 | 1 << 4) != 0
    if isWarning, let fields {
        var domain = ""
        var message = ""
        for index in 0 ..< Int(nFields) {
            guard let key = fields[index].key, let value = fields[index].value else { continue }
            switch String(cString: key) {
            case "GLIB_DOMAIN": domain = String(cString: value.assumingMemoryBound(to: CChar.self))
            case "MESSAGE": message = String(cString: value.assumingMemoryBound(to: CChar.self))
            default: break
            }
        }
        glibWarningCaptureLock.withLock {
            if glibWarningCapture.active {
                glibWarningCapture.messages.append("\(domain): \(message)")
            }
        }
    }
    return G_LOG_WRITER_HANDLED
}

/// Runs `body` and returns the GLib, GTK and libadwaita warnings and
/// criticals logged meanwhile, as `"<domain>: <message>"`.
@MainActor
func recordingGLibWarnings(_ body: () throws -> Void) rethrows -> [String] {
    let install = glibWarningCaptureLock.withLock {
        defer { glibWarningCapture.installed = true }
        glibWarningCapture.active = true
        glibWarningCapture.messages = []
        return !glibWarningCapture.installed
    }
    if install {
        MainContext.silenceSpuriousScrollbarWarnings()
        logWriterObserver = glibWarningRecordingWriter
    }
    defer { glibWarningCaptureLock.withLock { glibWarningCapture.active = false } }
    try body()
    return glibWarningCaptureLock.withLock { glibWarningCapture.messages }
}

/// One-time GTK/Adw init for tests that instantiate widgets.
@MainActor
func ensureAdwInit() {
    struct Once { nonisolated(unsafe) static var done = false }
    guard !Once.done else { return }

    // Keep GStreamer out of the test process.
    //
    // `GtkMediaFile` is backed by GStreamer on Linux, and `GstPlay` runs its
    // pipeline on a thread of its own with its own main loop. Creating and
    // dropping several short-lived media files — which the media tests do,
    // against a path that does not exist — races that thread's teardown: it
    // aborts inside `g_mutex_clear`, reached from `gst_bus_post` →
    // `g_object_unref`, while posting to a bus whose owner is already being
    // finalized. The whole test binary dies with it, taking unrelated suites
    // down at whatever point they had reached.
    //
    // `GTK_MEDIA=none` selects GTK's do-nothing media backend, which honours
    // the `GtkMediaStream` properties the wrapper tests assert (playing,
    // ended, muted, volume, loop, duration) without starting a pipeline.
    // Nothing here tests decoding; the file is deliberately missing.
    //
    // Set before `adw_init()`, and only when the environment has no opinion,
    // so a run that genuinely wants a backend can still ask for one.
    if ProcessInfo.processInfo.environment["GTK_MEDIA"] == nil {
        setenv("GTK_MEDIA", "none", 1)
    }

    adw_init()
    Once.done = true
}

/// Runs a few iterations of the GLib main loop to flush idle/destroy work.
@MainActor
func spinMainLoop(iterations: Int = 10) {
    guard iterations > 0 else { return }
    let context = g_main_context_default()
    for _ in 0 ..< iterations {
        while g_main_context_pending(context) != 0 {
            g_main_context_iteration(context, 0)
        }
        g_main_context_iteration(context, 0)
    }
}

/// Iterates the GLib main loop until `condition` holds or `timeout` passes,
/// for work that takes real time (animations) rather than a number of
/// iterations.
@MainActor
func spinMainLoop(until condition: () -> Bool, timeout: Duration = .seconds(2)) {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: timeout)
    while !condition(), clock.now < deadline {
        if g_main_context_iteration(nil, 0) == 0 {
            usleep(5_000)
        }
    }
}

/// Runs a test body and then drains the GLib main loop after local GTK objects
/// have gone out of scope, which helps async destroy/finalize work complete.
@MainActor
func withMainLoopDrain<T>(iterations: Int = 20, _ body: () throws -> T) rethrows -> T {
    let result = try body()
    spinMainLoop(iterations: iterations)
    return result
}

/// A stable heap slot for `g_object_add_weak_pointer`.
///
/// `&local` addresses are only valid for the duration of the C call, but GLib
/// stores the slot for as long as the watched object can still finalize, so it
/// must live on the heap instead. When this instance goes out of scope the
/// weak pointer is removed if the watched object is still alive (so it can
/// never write into the deallocated slot), and the slot is deallocated.
final class WeakPointerSlot {
    private let slot: UnsafeMutablePointer<UnsafeMutableRawPointer?>
    private let object: UnsafeMutablePointer<GObject>

    init(watching object: UnsafeMutablePointer<GObject>) {
        self.object = object
        slot = .allocate(capacity: 1)
        slot.initialize(to: UnsafeMutableRawPointer(object))
        g_object_add_weak_pointer(object, slot)
    }

    /// Whether GLib cleared the slot, i.e. the watched object finalized.
    var isCleared: Bool {
        slot.pointee == nil
    }

    deinit {
        if !isCleared {
            g_object_remove_weak_pointer(object, slot)
        }
        slot.deallocate()
    }
}

actor BoolRecorder {
    private var value = false

    func mark() {
        value = true
    }

    func snapshot() -> Bool {
        value
    }
}

struct CapturedAttribute {
    let type: PangoAttrType
    let start: Int
    let end: Int
}

private final class CapturedAttributeBox {
    var values: [CapturedAttribute] = []
}

@MainActor
func capturedAttributes(in attrs: TextAttributes?) -> [CapturedAttribute] {
    guard let attrs else { return [] }

    let box = Unmanaged.passRetained(CapturedAttributeBox()).toOpaque()
    let removed = pango_attr_list_filter(
        attrs.pointer,
        { attribute, userData in
            guard let attribute, let userData else { return 0 }
            let box = Unmanaged<CapturedAttributeBox>.fromOpaque(userData).takeUnretainedValue()
            let type = attribute.pointee.klass.pointee.type
            box.values.append(
                CapturedAttribute(
                    type: type,
                    start: Int(attribute.pointee.start_index),
                    end: Int(attribute.pointee.end_index)
                )
            )
            return 0
        },
        box
    )
    if let removed {
        pango_attr_list_unref(removed)
    }
    return Unmanaged<CapturedAttributeBox>.fromOpaque(box).takeRetainedValue().values
}
