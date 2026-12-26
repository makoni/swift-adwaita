// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

#if os(macOS)
import CAdwaita
import Foundation
import XCTest

@testable import Adwaita
@testable import GObjectSupport

/// What ``GValueRef``, ``SignalConnection`` and their users own and release.
final class CoreRegressionXCTests: XCTestCase {
    @MainActor
    private static func referenceCount(_ object: GObjectRef) -> guint {
        object.gobjectPointer.pointee.ref_count
    }

    // MARK: - GValueRef

    @MainActor func test_readingAnObjectPropertyReleasesTheObject() {
        ensureAdwInit()
        let parent = Box()
        let child = Label("child")
        parent.append(child)
        let before = Self.referenceCount(parent)
        for _ in 0 ..< 5 {
            _ = child.getProperty("parent")
        }
        XCTAssertTrue(Self.referenceCount(parent) == before)
    }

    @MainActor func test_aValueKeepsItsObjectUntilTheLastCopyGoes() {
        ensureAdwInit()
        let parent = Box()
        let child = Label("child")
        parent.append(child)
        let before = Self.referenceCount(parent)
        do {
            let value = child.getProperty("parent")
            let copy = value
            XCTAssertTrue(Self.referenceCount(parent) == before + 1)
            _ = copy
        }
        XCTAssertTrue(Self.referenceCount(parent) == before)
    }

    @MainActor func test_writingToACopyLeavesTheOriginalAlone() {
        var original = GValueRef("one")
        var copy = original
        copy.withUnsafeMutablePointer { g_value_set_string($0, "two") }
        XCTAssertTrue(original.stringValue == "one")
        XCTAssertTrue(copy.stringValue == "two")
    }

    // MARK: - SignalConnection

    @MainActor func test_aConnectionMadeThroughATemporaryWrapperDisconnects() throws {
        ensureAdwInit()
        let box = Box()
        box.append(Button(label: "a"))
        var clicks = 0
        // Every lookup makes a wrapper that is gone after the statement.
        let connection = try XCTUnwrap(box.firstChild?.tryCast(Button.self)).onClicked { clicks += 1 }
        XCTAssertTrue(connection.isConnected)

        let button = try XCTUnwrap(box.firstChild)
        emitSignal(button, "clicked")
        XCTAssertTrue(clicks == 1)
        connection.disconnect()
        XCTAssertTrue(!connection.isConnected)
        emitSignal(button, "clicked")
        XCTAssertTrue(clicks == 1)
    }

    @MainActor func test_aConnectionDoesNotKeepItsObjectAlive() {
        ensureAdwInit()
        let connection: SignalConnection
        let slot: WeakPointerSlot
        do {
            let button = Button(label: "a")
            slot = WeakPointerSlot(watching: button.gobjectPointer)
            connection = button.onClicked {}
            XCTAssertTrue(connection.isConnected)
        }
        XCTAssertTrue(slot.isCleared)
        XCTAssertTrue(!connection.isConnected)
        connection.disconnect()
    }

    @MainActor func test_aRefusedConnectionReleasesItsClosure() {
        ensureAdwInit()
        final class Captured {}
        weak var weakCaptured: Captured?
        let warnings = recordingGLibWarnings {
            let captured = Captured()
            weakCaptured = captured
            let connection = Button(label: "a").onPasteClipboard { _ = captured }
            XCTAssertTrue(!connection.isConnected)
        }
        XCTAssertTrue(warnings.count == 1)
        XCTAssertTrue(weakCaptured == nil)
    }

    // MARK: - Extreme arguments

    @MainActor func test_aDelayStandingForNeverIsClamped() {
        XCTAssertTrue(MainContext.milliseconds(from: .seconds(Int64.max)) == .max)
        XCTAssertTrue(MainContext.milliseconds(from: .milliseconds(1_500)) == 1_500)
        XCTAssertTrue(MainContext.milliseconds(from: .seconds(-1)) == 0)
    }

    @MainActor func test_parsingAnInvalidBreakpointConditionReturnsNil() {
        ensureAdwInit()
        XCTAssertTrue(BreakpointCondition.parsing("max-width: foo") == nil)
        XCTAssertTrue(BreakpointCondition.parsing("max-width: 400sp")?.toString() == "max-width: 400sp")
    }

    @MainActor func test_tooltipTextCanBeBound() {
        ensureAdwInit()
        let source = Label("a")
        let target = Label("b")
        source.bind(.label, to: target, property: .tooltipText)
        XCTAssertTrue(stringProperty(target, "tooltip-text") == "a")
    }

    // MARK: - onSizeAllocate

}
#endif
