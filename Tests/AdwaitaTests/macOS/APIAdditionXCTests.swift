// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

#if os(macOS)
import CAdwaita
import Foundation
import XCTest

@testable import Adwaita
@testable import GObjectSupport

/// The typed API next to the older one that mirrors the C functions.
final class APIAdditionXCTests: XCTestCase {
    // MARK: - Optional selection

    @MainActor func test_dropDownSelectedIndexIsNilWithoutSelection() {
        ensureAdwInit()
        let dropDown = DropDown(strings: ["a", "b"])
        dropDown.selected = 1
        XCTAssertTrue(dropDown.selectedIndex == 1)
        XCTAssertTrue(DropDown(strings: []).selectedIndex == nil)
    }

    @MainActor func test_comboRowSelectedIndexIsNilWithoutSelection() {
        ensureAdwInit()
        let row = ComboRow(title: "Row")
        XCTAssertTrue(row.selectedIndex == nil)
        row.setModel(StringList(["a", "b"]))
        row.selected = 1
        XCTAssertTrue(row.selectedIndex == 1)
        row.clearModel()
        XCTAssertTrue(row.selectedIndex == nil)
    }

    @MainActor func test_singleSelectionSelectedIndexIsNilWithoutSelection() {
        ensureAdwInit()
        let selection = SingleSelection(model: StringList(["a", "b"]))
        selection.autoselect = false
        selection.canUnselect = true
        selection.selectedIndex = 1
        XCTAssertTrue(selection.selectedIndex == 1)
        selection.selectedIndex = nil
        XCTAssertTrue(selection.selectedIndex == nil)
    }

    @MainActor func test_toggleGroupActiveIndexIsNilWithoutActiveToggle() throws {
        ensureAdwInit()
        guard AdwaitaVersion.isAtLeast(1, 7), let group = ToggleGroup() else { return }
        XCTAssertTrue(group.activeIndex == nil)
        group.add(try XCTUnwrap(Toggle()))
        group.add(try XCTUnwrap(Toggle()))
        group.activeIndex = 1
        XCTAssertTrue(group.active == 1)
        group.activeIndex = nil
        XCTAssertTrue(group.activeIndex == nil)
    }

    // MARK: - Handlers that receive the state

    @MainActor func test_toggleHandlersReceiveTheNewState() {
        ensureAdwInit()
        var states: [String] = []
        let toggle = Switch()
        toggle.onActiveChanged { isActive in states.append("switch \(isActive)") }
        let check = CheckButton(label: "Check")
        check.onToggled { isActive in states.append("check \(isActive)") }
        let button = ToggleButton(label: "Button")
        button.onToggled { isActive in states.append("button \(isActive)") }
        let row = SwitchRow(title: "Row", active: true)
        row.onActiveChanged { isActive in states.append("row \(isActive)") }

        toggle.active = true
        toggle.active = false
        check.active = true
        button.active = true
        row.active = false

        XCTAssertTrue(states == ["switch true", "switch false", "check true", "button true", "row false"])
    }

    // MARK: - Values in a ListStore

    @MainActor func test_listStoreKeepsSwiftValues() {
        ensureAdwInit()
        struct Message: Equatable { let text: String }
        let store = ListStore()
        store.append(value: Message(text: "second"))
        store.insert(value: Message(text: "first"), at: 0)
        store.appendPlaceholder()

        XCTAssertTrue(store.value(at: 0, as: Message.self) == Message(text: "first"))
        XCTAssertTrue(store.value(at: 1, as: Message.self) == Message(text: "second"))
        XCTAssertTrue(store.value(at: 0, as: String.self) == nil)
        XCTAssertTrue(store.value(at: 2, as: Message.self) == nil)
        XCTAssertTrue(store.value(at: 9, as: Message.self) == nil)
        XCTAssertTrue(store.value(at: -1, as: Message.self) == nil)
    }

    // MARK: - Pages by index

    @MainActor func test_pagesOutOfRangeAreNil() {
        ensureAdwInit()
        let carousel = Carousel()
        let label = Label("Page")
        carousel.append(label)
        XCTAssertTrue(carousel.page(at: 0)?.pointer == label.pointer)
        XCTAssertTrue(carousel.page(at: 1) == nil)
        XCTAssertTrue(carousel.page(at: -1) == nil)

        let tabs = TabView()
        let page = tabs.append(Label("Tab"))
        XCTAssertTrue(tabs.page(at: 0)?.pointer == page.pointer)
        XCTAssertTrue(tabs.page(at: 1) == nil)
        XCTAssertTrue(tabs.page(at: -1) == nil)
    }

    @MainActor func test_popToPageReturnsToThatPage() {
        ensureAdwInit()
        let view = NavigationView()
        let root = NavigationPage(child: Label("1"), title: "1")
        view.push(root)
        view.push(NavigationPage(child: Label("2"), title: "2"))
        view.push(NavigationPage(child: Label("3"), title: "3"))
        XCTAssertTrue(view.popToPage(root))
        XCTAssertTrue(view.visiblePage?.pointer == root.pointer)
    }

    @MainActor func test_itemToStringReadsStringListItems() throws {
        ensureAdwInit()
        let list = StringList(["a"])
        let item = try XCTUnwrap(g_list_model_get_item(list.listModelPointer, 0))
        XCTAssertTrue(StringList.itemToString(GObjectRef(raw: item)) == "a")
        XCTAssertTrue(StringList.itemToString(GObjectRef.holding(1)) == nil)
    }

    // MARK: - Properties

    @MainActor func test_hasPropertyTellsWhatTheTypeHas() {
        ensureAdwInit()
        let label = Label("Text")
        XCTAssertTrue(label.hasProperty(.label))
        XCTAssertTrue(!label.hasProperty(.active))
    }

    @MainActor func test_propertyAnimationTargetSetsTheProperty() {
        ensureAdwInit()
        let label = Label("Text")
        let target = PropertyAnimationTarget(object: label, property: .opacity)
        let animation = TimedAnimation(widget: label, from: 1, to: 0.25, duration: 100, target: target)
        // Without a frame clock the animation ends at once.
        animation.play()
        animation.skip()
        XCTAssertTrue(abs(label.opacity - 0.25) < 0.01)
    }

    // MARK: - Versions

    @MainActor func test_supportsNeedsTheHeadersAndTheLibrary() {
        ensureAdwInit()
        XCTAssertTrue(AdwaitaVersion.supports(1, 5))
        XCTAssertTrue(!AdwaitaVersion.supports(AdwaitaVersion.major, AdwaitaVersion.minor + 1))
        XCTAssertTrue(!AdwaitaVersion.supports(99, 0))
        // Newer classes exist exactly where they are supported.
        XCTAssertTrue((Spinner() != nil) == AdwaitaVersion.supports(1, 6))
        XCTAssertTrue((WrapBox() != nil) == AdwaitaVersion.supports(1, 7))
        XCTAssertTrue(!StyleManager.default.documentFontName.isEmpty)
        XCTAssertTrue(!StyleManager.default.monospaceFontName.isEmpty)
    }

    // MARK: - Keys

    @MainActor func test_keyEventNamesTheKey() {
        ensureAdwInit()
        let controller = EventControllerKey()
        var events: [KeyEvent] = []
        controller.onKeyPressed { event in
            events.append(event)
            return true
        }
        let upperA = gdk_keyval_from_name("A")
        var modifiers = GValueRef(type: gdk_modifier_type_get_type())
        modifiers.withUnsafeMutablePointer { g_value_set_flags($0, UInt32(GdkModifierType.control.rawValue)) }
        emitSignal(
            controller,
            "key-pressed",
            [GValueRef(upperA), GValueRef(UInt32(38)), modifiers],
            returning: cadw_type_boolean()
        )
        XCTAssertTrue(events.count == 1)
        XCTAssertTrue(events.first?.isKey(.a) == true)
        XCTAssertTrue(events.first?.isKey(.b) == false)
        XCTAssertTrue(events.first?.character == "A")
        XCTAssertTrue(events.first?.keycode == 38)
        XCTAssertTrue(events.first?.modifiers == .control)
        XCTAssertTrue(KeyEvent(keyval: gdk_keyval_from_name("Escape")).character == nil)
        XCTAssertTrue(KeyEvent(keyval: gdk_keyval_from_name("Escape")).isKey(.escape))
    }

    // MARK: - Dialogs

    @MainActor func test_alertDialogAddsAResponseWithAnAppearance() {
        ensureAdwInit()
        let dialog = AlertDialog(heading: "Delete?", body: nil)
        dialog.addResponse("delete", label: "Delete", appearance: .destructive)
        XCTAssertTrue(dialog.getResponseLabel("delete") == "Delete")
        XCTAssertTrue(dialog.getResponseAppearance("delete") == .destructive)
    }

    @MainActor func test_fileDialogInitialFolder() {
        ensureAdwInit()
        let dialog = FileDialog()
        XCTAssertTrue(dialog.initialFolder == nil)
        dialog.initialFolder = "/usr"
        XCTAssertTrue(dialog.initialFolder == "/usr")
        dialog.initialFolder = nil
        XCTAssertTrue(dialog.initialFolder == nil)
    }

    @MainActor func test_fileListTurnsIntoPaths() throws {
        ensureAdwInit()
        let files = try XCTUnwrap(g_list_store_new(g_file_get_type()))
        for path in ["/usr/a", "/usr/b"] {
            let file = try XCTUnwrap(g_file_new_for_path(path))
            g_list_store_append(files, gpointer(file))
            g_object_unref(gpointer(file))
        }
        XCTAssertTrue(FileDialog.paths(consuming: files) == ["/usr/a", "/usr/b"])
    }
}
#endif
