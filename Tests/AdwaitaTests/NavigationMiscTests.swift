// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

#if !os(macOS)
import Testing
@testable import Adwaita
import CAdwaita
import Foundation

@Suite(.serialized)
struct NavigationMiscTests {

    // MARK: - NavigationView

    @Test @MainActor func navigationViewAddPage() {
        ensureAdwInit()
        let navView = NavigationView()
        let content = Label("Page")
        let page = NavigationPage(child: content, title: "Test Page")
        navView.add(page)
        #expect(navView.visiblePage != nil)
    }

    @Test @MainActor func navigationViewPushPop() {
        ensureAdwInit()
        let navView = NavigationView()
        let page1 = NavigationPage(child: Label("1"), title: "Page 1")
        navView.add(page1)
        let page2 = NavigationPage(child: Label("2"), title: "Page 2")
        navView.push(page2)
        // Pop should succeed
        let popped = navView.pop()
        #expect(popped == true)
    }

    // MARK: - GtkJustification enum

    @Test @MainActor func justificationEnum() {
        #expect(GtkJustification.left == GTK_JUSTIFY_LEFT)
        #expect(GtkJustification.right == GTK_JUSTIFY_RIGHT)
        #expect(GtkJustification.center == GTK_JUSTIFY_CENTER)
        #expect(GtkJustification.fill == GTK_JUSTIFY_FILL)
    }

    // MARK: - SearchBar

    @Test @MainActor func searchBarCreation() {
        ensureAdwInit()
        let bar = SearchBar()
        #expect(bar.searchModeEnabled == false)
        #expect(bar.showCloseButton == false)
    }

    @Test @MainActor func searchBarProperties() {
        ensureAdwInit()
        let bar = SearchBar()
        bar.searchModeEnabled = true
        #expect(bar.searchModeEnabled == true)
        bar.showCloseButton = true
        #expect(bar.showCloseButton == true)
        let entry = SearchEntry()
        bar.child = entry
        #expect(bar.child != nil)
    }

    // MARK: - EmojiChooser

    @Test @MainActor func emojiChooserCreation() {
        ensureAdwInit()
        let chooser = EmojiChooser()
        // No crash = success
        _ = chooser.widgetPointer
    }

    // MARK: - PopoverMenuBar

    @Test @MainActor func popoverMenuBarCreation() {
        ensureAdwInit()
        // A menu bar's top-level items are submenus; GTK warns about any
        // other kind of item there.
        let file = GMenuRef()
        file.append("Open", action: "app.open")
        file.append("Quit", action: "app.quit")
        let edit = GMenuRef()
        edit.append("Undo", action: "app.undo")
        let menu = GMenuRef()
        menu.appendSubmenu("File", submenu: file)
        menu.appendSubmenu("Edit", submenu: edit)
        var bar: PopoverMenuBar?
        let warnings = recordingGLibWarnings {
            bar = PopoverMenuBar(model: menu)
        }
        #expect(bar?.children().count == 2, "one menu bar item per submenu")
        #expect(warnings.isEmpty, "\(warnings)")
    }

    // MARK: - Fixed

    @Test @MainActor func fixedCreation() {
        ensureAdwInit()
        let fixed = Fixed()
        let label = Label("Hello")
        fixed.put(label, x: 10, y: 20)
        // No crash = success
    }

    @Test @MainActor func fixedMove() {
        ensureAdwInit()
        let fixed = Fixed()
        let btn = Button(label: "Move me")
        fixed.put(btn, x: 0, y: 0)
        fixed.move(btn, x: 50, y: 100)
        // No crash = success
    }

    // MARK: - TextBuffer undo/redo

    @Test @MainActor func textBufferUndoRedo() {
        ensureAdwInit()
        let buf = TextBuffer()
        #expect(buf.enableUndo == true)  // enabled by default
        // Edits, not `text =`: setting the text is irreversible in GTK, which
        // also refuses it inside a user action. The user action groups the
        // two inserts into one undo step.
        let warnings = recordingGLibWarnings {
            buf.beginUserAction()
            buf.insertAtCursor("Hel")
            buf.insertAtCursor("lo")
            buf.endUserAction()
        }
        #expect(warnings.isEmpty, "\(warnings)")
        #expect(buf.canUndo == true)
        buf.undo()
        #expect(buf.text == "")
        #expect(buf.canRedo == true)
        buf.redo()
        #expect(buf.text == "Hello")
    }

    // MARK: - ListBox enhancements

    @Test @MainActor func listBoxSelectRow() {
        ensureAdwInit()
        let lb = ListBox()
        lb.selectionMode = .single
        let l1 = Label("Row 1")
        let l2 = Label("Row 2")
        lb.append(l1)
        lb.append(l2)
        lb.selectRow(at: 0)
        #expect(lb.selectedRow != nil)
    }

    @Test @MainActor func listBoxRowAt() {
        ensureAdwInit()
        let lb = ListBox()
        let l1 = Label("A")
        lb.append(l1)
        let row = lb.rowAt(0)
        #expect(row != nil)
        let noRow = lb.rowAt(99)
        #expect(noRow == nil)
    }

    @Test @MainActor func listBoxPlaceholder() {
        ensureAdwInit()
        let lb = ListBox()
        let placeholder = Label("No items")
        lb.setPlaceholder(placeholder)
        // No crash = success
    }

    // MARK: - Widget focus

    @Test @MainActor func widgetFocusable() {
        ensureAdwInit()
        let label = Label("Focus test")
        #expect(label.isFocusable == false)
        label.isFocusable = true
        #expect(label.isFocusable == true)
    }

    @Test @MainActor func widgetCanTarget() {
        ensureAdwInit()
        let btn = Button(label: "Target")
        #expect(btn.canTarget == true)
        btn.canTarget = false
        #expect(btn.canTarget == false)
    }

    // MARK: - Overlay enhancements

    @Test @MainActor func overlayClipAndMeasure() {
        ensureAdwInit()
        let overlay = Overlay()
        let main = Label("Main")
        let badge = Label("Badge")
        overlay.child = main
        overlay.addOverlay(badge)
        overlay.setClipOverlay(badge, clip: true)
        #expect(overlay.getClipOverlay(badge) == true)
        overlay.setMeasureOverlay(badge, measure: true)
        #expect(overlay.getMeasureOverlay(badge) == true)
    }

    // MARK: - MenuButton popover property

    @Test @MainActor func menuButtonPopover() {
        ensureAdwInit()
        let btn = MenuButton()
        #expect(btn.popover == nil)
        let popover = Popover()
        btn.popover = popover
        #expect(btn.popover != nil)
    }

    // MARK: - Application signals

    @Test @MainActor func applicationSignals() {
        ensureAdwInit()
        let app = Application(id: "com.test.signals")
        // Just verify signal connection doesn't crash
        app.onStartup {}
        app.onShutdown {}
        app.onOpen { _, _ in }
    }

    // MARK: - ApplicationFlags

    @Test func applicationFlagsRawValuesMatchGApplicationFlags() {
        // Each case must mirror the bit positions GLib documents for
        // GApplicationFlags so `flags.rawValue` round-trips through
        // `GApplicationFlags(rawValue:)`.
        #expect(ApplicationFlags.isService.rawValue == 1 << 0)
        #expect(ApplicationFlags.isLauncher.rawValue == 1 << 1)
        #expect(ApplicationFlags.handlesOpen.rawValue == 1 << 2)
        #expect(ApplicationFlags.handlesCommandLine.rawValue == 1 << 3)
        #expect(ApplicationFlags.sendEnvironment.rawValue == 1 << 4)
        #expect(ApplicationFlags.nonUnique.rawValue == 1 << 5)
        #expect(ApplicationFlags.canOverrideAppId.rawValue == 1 << 6)
        #expect(ApplicationFlags.allowReplacement.rawValue == 1 << 7)
        #expect(ApplicationFlags.replace.rawValue == 1 << 8)
    }

    @Test func applicationFlagsOptionSetCombines() {
        let combo: ApplicationFlags = [.handlesOpen, .nonUnique]
        #expect(combo.contains(.handlesOpen))
        #expect(combo.contains(.nonUnique))
        #expect(!combo.contains(.handlesCommandLine))
        #expect(combo.rawValue == (1 << 2) | (1 << 5))
    }

    @Test @MainActor func applicationInitWithFlagsAcceptsApplicationFlags() {
        ensureAdwInit()
        let app = Application(
            id: "com.test.applicationflags.x\(UInt32.random(in: 0 ..< UInt32.max))",
            flags: [.handlesOpen, .nonUnique]
        )
        // If the overload routed the flags correctly, GApplication reflects the
        // same bits on its flags property.
        let gApp: UnsafeMutablePointer<GApplication> = app.gtkApplicationPointer.withMemoryRebound(
            to: GApplication.self,
            capacity: 1
        ) { $0 }
        let mask = g_application_get_flags(gApp).rawValue
        #expect((mask & UInt32(1 << 2)) != 0)
        #expect((mask & UInt32(1 << 5)) != 0)
    }

    @Test @MainActor func applicationOpenDeliversFileURLsAndHint() throws {
        ensureAdwInit()

        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let fileURL = directoryURL.appendingPathComponent("opened.md", isDirectory: false)
        try "# Opened from desktop\n".write(to: fileURL, atomically: true, encoding: .utf8)

        let app = Application(
            id: "com.test.open.signal.x\(UInt32.random(in: 0 ..< UInt32.max))",
            flags: .handlesOpen
        )
        try app.register()

        var capturedURLs: [URL] = []
        var capturedHint: String?
        app.onOpen { urls, hint in
            capturedURLs = urls
            capturedHint = hint
        }

        let file = g_file_new_for_path(fileURL.path())
        defer { g_object_unref(gpointer(file)) }

        var files: [OpaquePointer?] = [file, nil]
        let gApplication = UnsafeMutableRawPointer(app.gtkApplicationPointer)
            .assumingMemoryBound(to: GApplication.self)
        files.withUnsafeMutableBufferPointer { buffer in
            g_application_open(
                gApplication,
                buffer.baseAddress,
                1,
                "open-with-swifty-notes"
            )
        }

        #expect(capturedURLs == [fileURL])
        #expect(capturedHint == "open-with-swifty-notes")
    }

    // MARK: - AspectFrame

    @Test @MainActor func aspectFrameCreation() {
        ensureAdwInit()
        let af = AspectFrame(xalign: 0.5, yalign: 0.5, ratio: 16.0 / 9.0)
        #expect(af.ratio > 1.7 && af.ratio < 1.8)
        #expect(af.obeyChild == false)
    }

    @Test @MainActor func aspectFrameProperties() {
        ensureAdwInit()
        let af = AspectFrame()
        af.xalign = 0.0
        #expect(af.xalign == 0.0)
        af.yalign = 1.0
        #expect(af.yalign == 1.0)
        af.ratio = 2.0
        #expect(af.ratio == 2.0)
        af.obeyChild = true
        #expect(af.obeyChild == true)
        let label = Label("Child")
        af.child = label
        #expect(af.child != nil)
    }

    // MARK: - StackSwitcher

    @Test @MainActor func stackSwitcherCreation() {
        ensureAdwInit()
        let sw = StackSwitcher()
        #expect(sw.stack == nil)
    }

    @Test @MainActor func stackSwitcherWithStack() {
        ensureAdwInit()
        let sw = StackSwitcher()
        let stack = Stack()
        sw.stack = stack
        #expect(sw.stack != nil)
    }

    // MARK: - WindowControls

    @Test @MainActor func windowControlsCreation() {
        ensureAdwInit()
        let wc = WindowControls(side: .end)
        #expect(wc.side == .end)
    }

    @Test @MainActor func windowControlsProperties() {
        ensureAdwInit()
        let wc = WindowControls()
        wc.side = .start
        #expect(wc.side == .start)
        wc.decorationLayout = "close"
        #expect(wc.decorationLayout == "close")
    }

    // MARK: - MediaControls

    @Test @MainActor func mediaControlsCreation() {
        ensureAdwInit()
        let mc = MediaControls()
        #expect(mc.mediaStream == nil)
    }

    // MARK: - Widget cursor

    @Test @MainActor func widgetCursor() {
        ensureAdwInit()
        let btn = Button(label: "Cursor")
        btn.setCursor(name: "pointer")
        btn.resetCursor()
        // No crash = success
    }

    // MARK: - Widget tick callback

    @Test @MainActor func widgetTickCallback() {
        ensureAdwInit()
        let label = Label("Tick")
        let id = label.addTickCallback { false }  // immediately removes itself
        // Can also remove manually
        label.removeTickCallback(id)
    }

    // MARK: - Widget accessibility

    @Test @MainActor func widgetAccessibility() {
        ensureAdwInit()
        let btn = Button(label: "Accessible")
        btn.setAccessibleLabel("My Button")
        btn.setAccessibleDescription("A test button")
        _ = btn.accessibleRole
        // No crash = success
    }

    // MARK: - FlowBox enhancements

    @Test @MainActor func flowBoxSignals() {
        ensureAdwInit()
        let fb = FlowBox()
        fb.activateOnSingleClick = true
        #expect(fb.activateOnSingleClick == true)
        fb.onChildActivated {}
        fb.onSelectedChildrenChanged {}
        // No crash = success
    }

    @Test @MainActor func flowBoxSelectAll() {
        ensureAdwInit()
        let fb = FlowBox()
        fb.selectionMode = .multiple
        fb.append(Label("A"))
        fb.append(Label("B"))
        fb.selectAll()
        fb.unselectAll()
        // No crash = success
    }

    // MARK: - CallbackAnimationTarget convenience

    @Test @MainActor func callbackAnimationTargetConvenience() {
        ensureAdwInit()
        var received: Double?
        let target = CallbackAnimationTarget { value in
            received = value
        }
        // Skipping runs the animation to its end at once, handing the target
        // the final value.
        let animation = TimedAnimation(widget: Label(""), from: 0, to: 1, duration: 100, target: target)
        animation.skip()
        #expect(received == 1)
    }

    // MARK: - CSSProvider convenience

    @Test @MainActor func cssProviderLoadGlobal() {
        ensureAdwInit()
        let provider = CSSProvider.loadGlobal("button { color: red; }")
        provider.removeFromDefaultDisplay()
        // No crash = success
    }

    // MARK: - GtkPackType enum

    @Test @MainActor func packTypeEnum() {
        #expect(GtkPackType.start == GTK_PACK_START)
        #expect(GtkPackType.end == GTK_PACK_END)
    }

    // MARK: - Batch 7: Entry enhancements

    @Test @MainActor func entryHasFrame() {
        ensureAdwInit()
        let entry = Entry()
        #expect(entry.hasFrame == true)
        entry.hasFrame = false
        #expect(entry.hasFrame == false)
    }

    @Test @MainActor func entryAlignment() {
        ensureAdwInit()
        let entry = Entry()
        entry.alignment = 0.5
        #expect(entry.alignment == 0.5)
        entry.alignment = 1.0
        #expect(entry.alignment == 1.0)
    }

    @Test @MainActor func entryActivatesDefault() {
        ensureAdwInit()
        let entry = Entry()
        #expect(entry.activatesDefault == false)
        entry.activatesDefault = true
        #expect(entry.activatesDefault == true)
    }

    @Test @MainActor func entryProgressFraction() {
        ensureAdwInit()
        let entry = Entry()
        #expect(entry.progressFraction == 0.0)
        entry.progressFraction = 0.5
        #expect(entry.progressFraction == 0.5)
    }

    @Test @MainActor func entryProgressPulse() {
        ensureAdwInit()
        let entry = Entry()
        entry.progressPulseStep = 0.2
        #expect(entry.progressPulseStep == 0.2)
        entry.progressPulse()
        // No crash = success
    }

    @Test @MainActor func entryInputPurpose() {
        ensureAdwInit()
        let entry = Entry()
        entry.inputPurpose = .email
        #expect(entry.inputPurpose == GtkInputPurpose.email)
        entry.inputPurpose = .password
        #expect(entry.inputPurpose == GtkInputPurpose.password)
    }

    @Test @MainActor func entryIcons() {
        ensureAdwInit()
        let entry = Entry()
        entry.setIcon(position: .primary, iconName: "edit-find-symbolic")
        #expect(entry.iconName(at: .primary) == "edit-find-symbolic")
        entry.setIcon(position: .secondary, iconName: "edit-clear-symbolic")
        #expect(entry.iconName(at: .secondary) == "edit-clear-symbolic")
    }

    @Test @MainActor func entryIconTooltipAndActivatable() {
        ensureAdwInit()
        let entry = Entry()
        entry.setIcon(position: .primary, iconName: "edit-find-symbolic")
        entry.setIconTooltip(position: .primary, tooltip: "Search")
        entry.setIconActivatable(position: .primary, activatable: true)
        // No crash = success
    }

    @Test @MainActor func entryIconPressSignal() {
        ensureAdwInit()
        let entry = Entry()
        entry.onIconPress { _ in }
        // No crash = success
    }

}
#endif
