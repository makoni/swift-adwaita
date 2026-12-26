// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

import CAdwaita
import Foundation
import Testing

@testable import GObjectSupport

/// The toggle reference a GObject's first wrapper holds: its qdata key, and
/// the thread its last-reference notification releases the wrapper on.
@Suite(.serialized)
struct ToggleReferenceTests {
    /// A plain, non-widget object, created with a full reference.
    @MainActor
    private static func makeObject() -> GObjectRef {
        GObjectRef(raw: UnsafeMutableRawPointer(g_menu_new()))
    }

    @Test("the toggle wrapper's qdata key is found by name") @MainActor
    func toggleWrapperKeyIsFoundByName() {
        let object = Self.makeObject()
        // A lookup by name compares against the string the key was
        // registered with; when that was a freed temporary, AddressSanitizer
        // stops here (the CI job runs the suite under it).
        #expect(g_object_get_data(object.gobjectPointer, "swift-adwaita-toggle-wrapper") != nil)
    }

    @Test("a wrapper that loses its object's last other reference on another thread is released on the main loop")
    @MainActor
    func offMainThreadToggleReleasesOnMainLoop() async {
        weak var weakWrapper: GObjectRef?
        nonisolated(unsafe) var pointer: UnsafeMutableRawPointer?
        do {
            let object = Self.makeObject()
            g_object_ref(object.pointer)  // someone else's reference keeps the wrapper strong
            pointer = object.pointer
            weakWrapper = object
        }
        #expect(weakWrapper != nil)

        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            Thread {
                g_object_unref(pointer)
                done.resume()
            }.start()
        }
        // Releasing on that thread would run the wrapper's deinit there.
        #expect(weakWrapper != nil)

        spinMainLoop(until: { weakWrapper == nil })
        #expect(weakWrapper == nil)
    }

    @Test("a report of the last reference that is out of date leaves the wrapper alone") @MainActor
    func staleLastReferenceReportKeepsTheWrapper() throws {
        weak var weakWrapper: GObjectRef?
        var pointer: UnsafeMutableRawPointer?
        do {
            let object = Self.makeObject()
            g_object_ref(object.pointer)  // e.g. a list model took it meanwhile
            pointer = object.pointer
            weakWrapper = object
            let state = try #require(object.toggleState).takeUnretainedValue()
            state.lastReferenceReported()
        }
        #expect(weakWrapper != nil)
        g_object_unref(pointer)
        #expect(weakWrapper == nil)
    }

    @Test("a disposed object is still freed with its last reference") @MainActor
    func disposedObjectIsFinalized() {
        let finalized = UnsafeMutablePointer<Bool>.allocate(capacity: 1)
        finalized.initialize(to: false)
        defer { finalized.deallocate() }
        do {
            let object = Self.makeObject()
            // Object data goes when the object is finalized, not when it is
            // disposed as weak references do.
            g_object_set_data_full(object.gobjectPointer, "finalized", finalized) { data in
                data?.assumingMemoryBound(to: Bool.self).pointee = true
            }
            g_object_run_dispose(object.gobjectPointer)
            #expect(!finalized.pointee)
        }
        #expect(finalized.pointee)
    }
}
