// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

#if !os(macOS)
import CAdwaita
import Foundation
import Testing

@testable import Adwaita
@testable import GObjectSupport

/// What ``GValueRef``, ``SignalConnection`` and their users own and release.
@Suite(.serialized)
struct CoreRegressionTests {
    @MainActor
    private static func referenceCount(_ object: GObjectRef) -> guint {
        object.gobjectPointer.pointee.ref_count
    }

    // MARK: - GValueRef

    @Test @MainActor func readingAnObjectPropertyReleasesTheObject() {
        ensureAdwInit()
        let parent = Box()
        let child = Label("child")
        parent.append(child)
        let before = Self.referenceCount(parent)
        for _ in 0 ..< 5 {
            _ = child.getProperty("parent")
        }
        #expect(Self.referenceCount(parent) == before)
    }

    @Test @MainActor func aValueKeepsItsObjectUntilTheLastCopyGoes() {
        ensureAdwInit()
        let parent = Box()
        let child = Label("child")
        parent.append(child)
        let before = Self.referenceCount(parent)
        do {
            let value = child.getProperty("parent")
            let copy = value
            #expect(Self.referenceCount(parent) == before + 1)
            _ = copy
        }
        #expect(Self.referenceCount(parent) == before)
    }

    @Test @MainActor func writingToACopyLeavesTheOriginalAlone() {
        var original = GValueRef("one")
        var copy = original
        copy.withUnsafeMutablePointer { g_value_set_string($0, "two") }
        #expect(original.stringValue == "one")
        #expect(copy.stringValue == "two")
    }

    // MARK: - SignalConnection

    @Test @MainActor func aConnectionMadeThroughATemporaryWrapperDisconnects() throws {
        ensureAdwInit()
        let box = Box()
        box.append(Button(label: "a"))
        var clicks = 0
        // Every lookup makes a wrapper that is gone after the statement.
        let connection = try #require(box.firstChild?.tryCast(Button.self)).onClicked { clicks += 1 }
        #expect(connection.isConnected)

        let button = try #require(box.firstChild)
        emitSignal(button, "clicked")
        #expect(clicks == 1)
        connection.disconnect()
        #expect(!connection.isConnected)
        emitSignal(button, "clicked")
        #expect(clicks == 1)
    }

    @Test @MainActor func aConnectionDoesNotKeepItsObjectAlive() {
        ensureAdwInit()
        let connection: SignalConnection
        let slot: WeakPointerSlot
        do {
            let button = Button(label: "a")
            slot = WeakPointerSlot(watching: button.gobjectPointer)
            connection = button.onClicked {}
            #expect(connection.isConnected)
        }
        #expect(slot.isCleared)
        #expect(!connection.isConnected)
        connection.disconnect()
    }

    @Test @MainActor func aRefusedConnectionReleasesItsClosure() {
        ensureAdwInit()
        final class Captured {}
        weak var weakCaptured: Captured?
        let warnings = recordingGLibWarnings {
            let captured = Captured()
            weakCaptured = captured
            let connection = Button(label: "a").onPasteClipboard { _ = captured }
            #expect(!connection.isConnected)
        }
        #expect(warnings.count == 1)
        #expect(weakCaptured == nil)
    }

    // MARK: - Extreme arguments

    @Test @MainActor func aDelayStandingForNeverIsClamped() {
        #expect(MainContext.milliseconds(from: .seconds(Int64.max)) == .max)
        #expect(MainContext.milliseconds(from: .milliseconds(1_500)) == 1_500)
        #expect(MainContext.milliseconds(from: .seconds(-1)) == 0)
    }

    @Test @MainActor func parsingAnInvalidBreakpointConditionReturnsNil() {
        ensureAdwInit()
        #expect(BreakpointCondition.parsing("max-width: foo") == nil)
        #expect(BreakpointCondition.parsing("max-width: 400sp")?.toString() == "max-width: 400sp")
    }

    @Test @MainActor func tooltipTextCanBeBound() {
        ensureAdwInit()
        let source = Label("a")
        let target = Label("b")
        source.bind(.label, to: target, property: .tooltipText)
        #expect(stringProperty(target, "tooltip-text") == "a")
    }

    // MARK: - onSizeAllocate

    // linux-only: iterates the GLib main loop.
    @Test @MainActor func onSizeAllocateReportsEverySizeUntilDisconnected() {
        ensureAdwInit()
        let window = Window()
        let label = Label("size")
        let box = Box()
        box.append(label)
        window.content = box
        var sizes: [(Int, Int)] = []
        let connection = label.onSizeAllocate { sizes.append(($0, $1)) }

        window.present()
        spinMainLoop(until: { !sizes.isEmpty })
        #expect(sizes.count == 1)
        #expect(sizes.last.map { $0.0 == label.width && $0.1 == label.height } == true)

        label.setSizeRequest(width: 500, height: 80)
        spinMainLoop(until: { sizes.last?.1 == 80 })
        #expect(sizes.last.map { $0.0 >= 500 && $0.1 == 80 } == true)

        connection.disconnect()
        let reported = sizes.count
        label.setSizeRequest(width: 500, height: 120)
        spinMainLoop(until: { label.height == 120 })
        #expect(label.height == 120)
        #expect(sizes.count == reported)
        window.destroy()
    }

    // linux-only: iterates the GLib main loop.
    @Test @MainActor func onSizeAllocateFollowsAWidgetToAnotherWindow() {
        ensureAdwInit()
        let first = Window()
        let second = Window()
        let label = Label("size")
        first.content = label
        first.present()
        spinMainLoop(until: { label.width > 0 })
        var sizes: [(Int, Int)] = []
        label.onSizeAllocate { sizes.append(($0, $1)) }  // already realized

        first.content = nil
        second.content = label
        label.setSizeRequest(width: 640, height: 90)
        second.present()
        spinMainLoop(until: { sizes.last?.1 == 90 || label.height >= 90 && !sizes.isEmpty })
        #expect(sizes.last.map { $0.0 >= 640 && $0.1 >= 90 } == true)
        first.destroy()
        second.destroy()
    }
}
#endif
