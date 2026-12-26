// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

#if !os(macOS)
import CAdwaita
import Foundation
import Testing

@testable import Adwaita
@testable import GObjectSupport

/// The typed API next to the older one that mirrors the C functions.
@Suite(.serialized)
struct APIAdditionTests {
    // MARK: - Optional selection

    @Test @MainActor func dropDownSelectedIndexIsNilWithoutSelection() {
        ensureAdwInit()
        let dropDown = DropDown(strings: ["a", "b"])
        dropDown.selected = 1
        #expect(dropDown.selectedIndex == 1)
        #expect(DropDown(strings: []).selectedIndex == nil)
    }

    @Test @MainActor func comboRowSelectedIndexIsNilWithoutSelection() {
        ensureAdwInit()
        let row = ComboRow(title: "Row")
        #expect(row.selectedIndex == nil)
        row.setModel(StringList(["a", "b"]))
        row.selected = 1
        #expect(row.selectedIndex == 1)
        row.clearModel()
        #expect(row.selectedIndex == nil)
    }

    @Test @MainActor func singleSelectionSelectedIndexIsNilWithoutSelection() {
        ensureAdwInit()
        let selection = SingleSelection(model: StringList(["a", "b"]))
        selection.autoselect = false
        selection.canUnselect = true
        selection.selectedIndex = 1
        #expect(selection.selectedIndex == 1)
        selection.selectedIndex = nil
        #expect(selection.selectedIndex == nil)
    }

    @Test @MainActor func toggleGroupActiveIndexIsNilWithoutActiveToggle() throws {
        ensureAdwInit()
        guard AdwaitaVersion.isAtLeast(1, 7), let group = ToggleGroup() else { return }
        #expect(group.activeIndex == nil)
        group.add(try #require(Toggle()))
        group.add(try #require(Toggle()))
        group.activeIndex = 1
        #expect(group.active == 1)
        group.activeIndex = nil
        #expect(group.activeIndex == nil)
    }

    // MARK: - Handlers that receive the state

    @Test @MainActor func toggleHandlersReceiveTheNewState() {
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

        #expect(states == ["switch true", "switch false", "check true", "button true", "row false"])
    }

    // MARK: - Values in a ListStore

    @Test @MainActor func listStoreKeepsSwiftValues() {
        ensureAdwInit()
        struct Message: Equatable { let text: String }
        let store = ListStore()
        store.append(value: Message(text: "second"))
        store.insert(value: Message(text: "first"), at: 0)
        store.appendPlaceholder()

        #expect(store.value(at: 0, as: Message.self) == Message(text: "first"))
        #expect(store.value(at: 1, as: Message.self) == Message(text: "second"))
        #expect(store.value(at: 0, as: String.self) == nil)
        #expect(store.value(at: 2, as: Message.self) == nil)
        #expect(store.value(at: 9, as: Message.self) == nil)
        #expect(store.value(at: -1, as: Message.self) == nil)
    }

    // linux-only: iterates the GLib main loop, which releases the value.
    @Test @MainActor func listStoreReleasesItsValues() {
        ensureAdwInit()
        final class Payload {}
        weak var released: Payload?
        let store = ListStore()
        do {
            let payload = Payload()
            released = payload
            store.append(value: payload)
        }
        #expect(released != nil)
        store.removeAll()
        for _ in 0 ..< 100 where released != nil { g_main_context_iteration(nil, 0) }
        #expect(released == nil)
    }

    // MARK: - Pages by index

    @Test @MainActor func pagesOutOfRangeAreNil() {
        ensureAdwInit()
        let carousel = Carousel()
        let label = Label("Page")
        carousel.append(label)
        #expect(carousel.page(at: 0)?.pointer == label.pointer)
        #expect(carousel.page(at: 1) == nil)
        #expect(carousel.page(at: -1) == nil)

        let tabs = TabView()
        let page = tabs.append(Label("Tab"))
        #expect(tabs.page(at: 0)?.pointer == page.pointer)
        #expect(tabs.page(at: 1) == nil)
        #expect(tabs.page(at: -1) == nil)
    }

    @Test @MainActor func popToPageReturnsToThatPage() {
        ensureAdwInit()
        let view = NavigationView()
        let root = NavigationPage(child: Label("1"), title: "1")
        view.push(root)
        view.push(NavigationPage(child: Label("2"), title: "2"))
        view.push(NavigationPage(child: Label("3"), title: "3"))
        #expect(view.popToPage(root))
        #expect(view.visiblePage?.pointer == root.pointer)
    }

    @Test @MainActor func itemToStringReadsStringListItems() throws {
        ensureAdwInit()
        let list = StringList(["a"])
        let item = try #require(g_list_model_get_item(list.listModelPointer, 0))
        #expect(StringList.itemToString(GObjectRef(raw: item)) == "a")
        #expect(StringList.itemToString(GObjectRef.holding(1)) == nil)
    }

    // MARK: - Properties

    @Test @MainActor func hasPropertyTellsWhatTheTypeHas() {
        ensureAdwInit()
        let label = Label("Text")
        #expect(label.hasProperty(.label))
        #expect(!label.hasProperty(.active))
    }

    @Test @MainActor func propertyAnimationTargetSetsTheProperty() {
        ensureAdwInit()
        let label = Label("Text")
        let target = PropertyAnimationTarget(object: label, property: .opacity)
        let animation = TimedAnimation(widget: label, from: 1, to: 0.25, duration: 100, target: target)
        // Without a frame clock the animation ends at once.
        animation.play()
        animation.skip()
        #expect(abs(label.opacity - 0.25) < 0.01)
    }

    // MARK: - Versions

    @Test @MainActor func supportsNeedsTheHeadersAndTheLibrary() {
        ensureAdwInit()
        #expect(AdwaitaVersion.supports(1, 5))
        #expect(!AdwaitaVersion.supports(AdwaitaVersion.major, AdwaitaVersion.minor + 1))
        #expect(!AdwaitaVersion.supports(99, 0))
        // Newer classes exist exactly where they are supported.
        #expect((Spinner() != nil) == AdwaitaVersion.supports(1, 6))
        #expect((WrapBox() != nil) == AdwaitaVersion.supports(1, 7))
        #expect(!StyleManager.default.documentFontName.isEmpty)
        #expect(!StyleManager.default.monospaceFontName.isEmpty)
    }

    // MARK: - Keys

    @Test @MainActor func keyEventNamesTheKey() {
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
        #expect(events.count == 1)
        #expect(events.first?.isKey(.a) == true)
        #expect(events.first?.isKey(.b) == false)
        #expect(events.first?.character == "A")
        #expect(events.first?.keycode == 38)
        #expect(events.first?.modifiers == .control)
        #expect(KeyEvent(keyval: gdk_keyval_from_name("Escape")).character == nil)
        #expect(KeyEvent(keyval: gdk_keyval_from_name("Escape")).isKey(.escape))
    }

    // MARK: - Dialogs

    @Test @MainActor func alertDialogAddsAResponseWithAnAppearance() {
        ensureAdwInit()
        let dialog = AlertDialog(heading: "Delete?", body: nil)
        dialog.addResponse("delete", label: "Delete", appearance: .destructive)
        #expect(dialog.getResponseLabel("delete") == "Delete")
        #expect(dialog.getResponseAppearance("delete") == .destructive)
    }

    // linux-only: iterates the GLib main loop until the dialog has closed.
    @Test @MainActor func alertDialogChooseReportsTheCloseResponse() {
        ensureAdwInit()
        let window = Window()
        window.content = Label("Content")
        window.present()
        let dialog = AlertDialog(heading: "Delete?", body: nil)
        dialog.addResponse("cancel", label: "Cancel")
        dialog.addResponse("delete", label: "Delete")
        dialog.closeResponse = "cancel"
        var responses: [String] = []
        dialog.choose(parent: window) { responses.append($0) }
        // libadwaita opens the dialog on its second frame, and 1.5 ignores a
        // close before that.
        var ticks = 0
        dialog.addTickCallback {
            ticks += 1
            return ticks < 3
        }
        spinMainLoop(until: { ticks >= 3 })
        dialog.forceClose()
        spinMainLoop(until: { !responses.isEmpty })
        #expect(responses == ["cancel"])
        window.destroy()
    }

    @Test @MainActor func fileDialogInitialFolder() {
        ensureAdwInit()
        let dialog = FileDialog()
        #expect(dialog.initialFolder == nil)
        dialog.initialFolder = "/usr"
        #expect(dialog.initialFolder == "/usr")
        dialog.initialFolder = nil
        #expect(dialog.initialFolder == nil)
    }

    @Test @MainActor func fileListTurnsIntoPaths() throws {
        ensureAdwInit()
        let files = try #require(g_list_store_new(g_file_get_type()))
        for path in ["/usr/a", "/usr/b"] {
            let file = try #require(g_file_new_for_path(path))
            g_list_store_append(files, gpointer(file))
            g_object_unref(gpointer(file))
        }
        #expect(FileDialog.paths(consuming: files) == ["/usr/a", "/usr/b"])
    }
}
#endif
