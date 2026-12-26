// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

#if os(macOS)
import CAdwaita
import Foundation
import XCTest

@testable import Adwaita
@testable import GObjectSupport

/// Wrappers that crashed, corrupted memory or silently did the wrong thing.
final class WrapperRegressionXCTests: XCTestCase {
    // MARK: - Signals emitted with their real arguments

    @MainActor func test_flowBoxChildActivatedRunsTheHandler() throws {
        ensureAdwInit()
        let flowBox = FlowBox()
        flowBox.append(Label("item"))
        var activations = 0
        flowBox.onChildActivated { activations += 1 }

        let child = try XCTUnwrap(gtk_flow_box_get_child_at_index(flowBox.opaquePointer, 0))
        gtk_widget_activate(UnsafeMutableRawPointer(child).assumingMemoryBound(to: GtkWidget.self))

        XCTAssertTrue(activations == 1)
    }

    @MainActor func test_dragEndRunsTheHandler() {
        ensureAdwInit()
        let source = DragSource()
        var ends = 0
        source.onDragEnd { ends += 1 }

        emitSignal(source, "drag-end", [GValueRef(type: gdk_drag_get_type()), GValueRef(true)])

        XCTAssertTrue(ends == 1)
    }

    @MainActor func test_droppedRemoteFilesKeepTheirURL() throws {
        ensureAdwInit()
        let target = DropTarget.forFiles()
        var received: [URL] = []
        target.onDropFiles { urls in
            received = urls
            return true
        }

        let remote = try XCTUnwrap(g_file_new_for_uri("sftp://host.invalid/a.txt"))
        let local = try XCTUnwrap(g_file_new_for_path("/tmp/b.txt"))
        defer {
            g_object_unref(UnsafeMutableRawPointer(remote))
            g_object_unref(UnsafeMutableRawPointer(local))
        }
        var files: [OpaquePointer?] = [remote, local]
        var dropped = GValue()
        g_value_init(&dropped, gdk_file_list_get_type())
        g_value_take_boxed(&dropped, UnsafeRawPointer(gdk_file_list_new_from_array(&files, 2)))
        defer { g_value_unset(&dropped) }
        var argument = GValueRef(type: g_value_get_type())
        argument.withUnsafeMutablePointer { slot in
            withUnsafePointer(to: &dropped) { g_value_set_boxed(slot, $0) }
        }

        let accepted = emitSignal(
            target, "drop", [argument, GValueRef(1.0), GValueRef(2.0)], returning: cadw_type_boolean())

        XCTAssertTrue(accepted)
        XCTAssertTrue(received.map(\.absoluteString) == ["sftp://host.invalid/a.txt", "file:///tmp/b.txt"])
    }

    // MARK: - Memory

    @MainActor func test_entryTextIsMeasuredInCharacters() {
        ensureAdwInit()
        let entry = Entry()
        entry.text = "Привет"
        XCTAssertTrue(entry.text == "Привет")
        let buffer = gtk_entry_get_buffer(entry.castedPointer())
        XCTAssertTrue(gtk_entry_buffer_get_length(buffer) == 6)

        gtk_entry_buffer_insert_text(buffer, 6, " мир", -1)
        XCTAssertTrue(entry.text == "Привет мир")
    }

    @MainActor func test_carouselScrollParamsCanBeReadRepeatedly() {
        ensureAdwInit()
        let carousel = Carousel()
        let params = SpringParams(dampingRatio: 0.5, mass: 2, stiffness: 300)
        carousel.scrollParams = params
        // AdwSpringParams starts with its reference count; reading freed
        // memory goes unnoticed, a changed count does not.
        let references = UnsafePointer<gint>(params.pointer)
        let before = references.pointee
        for _ in 0 ..< 5 {
            XCTAssertTrue(carousel.scrollParams.mass == 2)
        }
        XCTAssertTrue(references.pointee == before)
    }

    // MARK: - Arguments that used to trap

    @MainActor func test_aNewToggleHasNoNameAndNoTooltip() throws {
        ensureAdwInit()
        guard let toggle = Toggle() else { return }  // libadwaita < 1.7
        XCTAssertTrue(toggle.name == "")
        XCTAssertTrue(toggle.tooltip == "")
        toggle.name = "day"
        XCTAssertTrue(toggle.name == "day")
    }

    @MainActor func test_scaleAcceptsAnEmptyRange() {
        ensureAdwInit()
        let scale = Scale(min: 0, max: 0)
        XCTAssertTrue(scale.value == 0)
        scale.setRange(min: 0, max: 10)
        scale.value = 4
        XCTAssertTrue(scale.value == 4)
    }

    @MainActor func test_scaleKeepsTheDigitsAndStepsOfNewWithRange() {
        ensureAdwInit()
        for step in [0.001, 0.05, 0.1, 0.5, 1, 5] {
            let scale = Scale(min: 0, max: 100, step: step)
            let reference = gtk_scale_new_with_range(GTK_ORIENTATION_HORIZONTAL, 0, 100, step)!
            g_object_ref_sink(UnsafeMutableRawPointer(reference))
            defer { g_object_unref(UnsafeMutableRawPointer(reference)) }
            let expected = gtk_scale_get_digits(
                UnsafeMutableRawPointer(reference).assumingMemoryBound(to: GtkScale.self))
            XCTAssertTrue(scale.digits == Int(expected), "step \(step)")
            let ours = gtk_range_get_adjustment(scale.castedPointer())
            let theirs = gtk_range_get_adjustment(
                UnsafeMutableRawPointer(reference).assumingMemoryBound(to: GtkRange.self))
            XCTAssertTrue(gtk_adjustment_get_step_increment(ours) == gtk_adjustment_get_step_increment(theirs))
            XCTAssertTrue(gtk_adjustment_get_page_increment(ours) == gtk_adjustment_get_page_increment(theirs))
        }
    }

    @MainActor func test_customSorterAcceptsDifferencesBeyondInt32() {
        ensureAdwInit()
        let store = StringList(["b", "a"])
        let sorter = CustomSorter { first, second in
            @MainActor func rank(_ item: GObjectRef) -> Int {
                String(cString: gtk_string_object_get_string(item.opaquePointer)) == "a" ? 0 : 5_000_000_000
            }
            return rank(first) - rank(second)
        }
        let sorted = SortListModel(model: store, sorter: sorter)
        let names = (0 ..< 2).map { index -> String in
            let item = g_list_model_get_item(sorted.opaquePointer, UInt32(index))!
            defer { g_object_unref(item) }
            return String(cString: gtk_string_object_get_string(OpaquePointer(item)))
        }
        XCTAssertTrue(names == ["a", "b"])
    }

    @MainActor func test_listBoxSortAcceptsDifferencesBeyondInt32() {
        ensureAdwInit()
        let listBox = ListBox()
        let late = ListBoxRow()
        let early = ListBoxRow()
        listBox.append(late)
        listBox.append(early)
        listBox.setSortFunc { first, second in
            @MainActor func rank(_ row: ListBoxRow) -> Int { row.isSame(as: early) ? 0 : 5_000_000_000 }
            return rank(first) - rank(second)
        }
        XCTAssertTrue(early.index == 0)
        XCTAssertTrue(late.index == 1)
    }

    @MainActor func test_dialogParentIsTheWindowTheWidgetIsIn() {
        ensureAdwInit()
        let button = Button(label: "x")
        XCTAssertTrue(transientParentPointer(nil) == nil)
        XCTAssertTrue(transientParentPointer(button) == nil)

        let window = Window()
        window.content = button
        let expected: UnsafeMutablePointer<CAdwaita.GtkWindow> = window.castedPointer()
        XCTAssertTrue(transientParentPointer(button) == expected)
        XCTAssertTrue(transientParentPointer(window) == expected)
        window.destroy()
    }

    // MARK: - Wrong results

    @MainActor func test_listBoxRowIsSelectedFollowsTheSelection() {
        ensureAdwInit()
        let listBox = ListBox()
        let row = ListBoxRow()
        listBox.append(row)
        XCTAssertTrue(!row.isSelected)
        listBox.selectRow(at: 0)
        XCTAssertTrue(row.isSelected)
    }

    @MainActor func test_forEachChildMayRemoveTheChildren() {
        ensureAdwInit()
        let box = Box()
        for index in 0 ..< 3 { box.append(Label("\(index)")) }
        let warnings = recordingGLibWarnings {
            box.forEachChild { box.remove($0) }
        }
        XCTAssertTrue(box.firstChild == nil)
        XCTAssertTrue(warnings == [])
    }

    @MainActor func test_scrollChildIntoViewWorksWhenAlreadyScrolled() {
        ensureAdwInit()
        let box = Box()
        var rows: [Label] = []
        for index in 0 ..< 50 {
            let row = Label("\(index)")
            row.setSizeRequest(width: 50, height: 50)
            box.append(row)
            rows.append(row)
        }
        let scrolled = ScrolledWindow(child: box)
        allocate(scrolled, width: 100, height: 200)
        scrolled.verticalAdjustment.value = 1000
        allocate(scrolled, width: 100, height: 200)

        scrolled.scrollChildIntoView(rows[21])  // 1050–1100: visible
        XCTAssertTrue(scrolled.verticalAdjustment.value == 1000)
        scrolled.scrollChildIntoView(rows[35])  // 1750–1800: below
        XCTAssertTrue(scrolled.verticalAdjustment.value == 1600)
        allocate(scrolled, width: 100, height: 200)
        scrolled.scrollChildIntoView(rows[2])  // 100–150: above
        XCTAssertTrue(scrolled.verticalAdjustment.value == 100)
    }

    @MainActor func test_calendarMovesTheDayBackInAShorterMonth() {
        ensureAdwInit()
        let calendar = Calendar()
        XCTAssertTrue(calendar.setDate(year: 2024, month: 1, day: 31))
        calendar.month = 2
        XCTAssertTrue(calendar.year == 2024 && calendar.month == 2 && calendar.day == 29)
        calendar.year = 2025
        XCTAssertTrue(calendar.year == 2025 && calendar.month == 2 && calendar.day == 28)
        calendar.month = 13
        XCTAssertTrue(calendar.month == 2)
        XCTAssertTrue(!calendar.setDate(year: 2025, month: 2, day: 30))
        XCTAssertTrue(calendar.day == 28)
    }

    @MainActor func test_labelAppliesAttributesAddedToTheSameList() {
        ensureAdwInit()
        let label = Label("text")
        func naturalWidth() -> Int {
            var width: gint = 0
            gtk_widget_measure(label.widgetPointer, GTK_ORIENTATION_HORIZONTAL, -1, nil, &width, nil, nil)
            return Int(width)
        }
        let attributes = TextAttributes()
        label.attributes = attributes
        let before = naturalWidth()
        attributes.addSizePoints(60)
        label.attributes = attributes
        XCTAssertTrue(naturalWidth() > before * 2)
    }

    @MainActor func test_popoverPresentedWithoutAPointForgetsTheOldOne() {
        ensureAdwInit()
        let first = Button(label: "a")
        let second = Button(label: "b")
        let popover = Popover()
        var rect = GdkRectangle()
        popover.present(from: first, x: 10, y: 12)
        XCTAssertTrue(gtk_popover_get_pointing_to(popover.castedPointer(), &rect) != 0)
        popover.present(from: second)
        XCTAssertTrue(gtk_popover_get_pointing_to(popover.castedPointer(), &rect) == 0)

        let menu = PopoverMenu(model: GMenuRef())
        menu.present(from: first, x: 10, y: 12)
        menu.present(from: second)
        XCTAssertTrue(gtk_popover_get_pointing_to(menu.castedPointer(), &rect) == 0)
        popover.unparent()
        menu.unparent()
    }

    @MainActor func test_csharpLanguageIsFound() {
        ensureAdwInit()
        XCTAssertTrue(SourceLanguageManager.default.language(id: .csharp) != nil)
    }

    @MainActor func test_createTagReturnsTheTagAlreadyNamedSo() {
        ensureAdwInit()
        let buffer = TextBuffer()
        let bold = buffer.createTag(name: "bold")
        let again = buffer.createTag(name: "bold")
        XCTAssertTrue(again.isSame(as: bold))
        XCTAssertTrue(!buffer.createTag(name: nil).isSame(as: buffer.createTag(name: nil)))
    }

    @MainActor func test_breakpointSettersTakeEnumValues() {
        ensureAdwInit()
        let box = Box()
        let breakpoint = Breakpoint.maxWidth(500)
        let warnings = recordingGLibWarnings {
            breakpoint.addSetter(box, property: .orientation, value: .vertical)
        }
        XCTAssertTrue(warnings == [])
        let named = Breakpoint.maxWidth(400)
        named.addSetter(box, property: .orientation, value: "vertical")
        named.addSetter(box, property: .custom("name"), value: "narrow")
    }
}
#endif
