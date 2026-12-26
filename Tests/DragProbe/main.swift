// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

// Drags with a real pointer: the X server gets the motion and button events
// through its XTEST extension, and GTK sees them as it would a mouse. Emitting
// the signals instead would not run GTK's own calls to the handlers.
//
// Prints one line per check, and exits with 0 only if every one passed. It
// moves the pointer of the display it runs on, so `DragAndDropTests` starts it
// on an X server of its own.

#if os(Linux)
import Adwaita
import CAdwaita
import Foundation

/// The X server's pointer. The libraries are opened at run time, so the package
/// needs no development files for them.
@MainActor
final class Pointer {
    private typealias OpenDisplay = @convention(c) (UnsafePointer<CChar>?) -> OpaquePointer?
    private typealias Sync = @convention(c) (OpaquePointer, CInt) -> CInt
    private typealias FakeMotion = @convention(c) (OpaquePointer, CInt, CInt, CInt, CUnsignedLong) -> CInt
    private typealias FakeButton = @convention(c) (OpaquePointer, CUnsignedInt, CInt, CUnsignedLong) -> CInt

    private let display: OpaquePointer
    private let sync: Sync
    private let fakeMotion: FakeMotion
    private let fakeButton: FakeButton

    init?() {
        guard let x11 = dlopen("libX11.so.6", RTLD_NOW), let xtst = dlopen("libXtst.so.6", RTLD_NOW),
            let open = dlsym(x11, "XOpenDisplay"), let sync = dlsym(x11, "XSync"),
            let motion = dlsym(xtst, "XTestFakeMotionEvent"), let button = dlsym(xtst, "XTestFakeButtonEvent"),
            let display = unsafeBitCast(open, to: OpenDisplay.self)(nil)
        else { return nil }
        self.display = display
        self.sync = unsafeBitCast(sync, to: Sync.self)
        fakeMotion = unsafeBitCast(motion, to: FakeMotion.self)
        fakeButton = unsafeBitCast(button, to: FakeButton.self)
    }

    func move(to point: (x: Double, y: Double)) {
        _ = fakeMotion(display, -1, CInt(point.x), CInt(point.y), 0)
        _ = sync(display, 0)
    }

    func press(_ pressed: Bool) {
        _ = fakeButton(display, 1, pressed ? 1 : 0, 0)
        _ = sync(display, 0)
    }
}

var failures = 0
/// What the handlers were told, in order.
var events: [String] = []

@MainActor
func check(_ name: String, _ passed: Bool) {
    print(passed ? "ok" : "FAILED", name, passed ? "" : "- \(events)")
    if !passed { failures += 1 }
}

/// Lets the main loop run until `condition` holds, for at most five seconds.
@MainActor
func wait(until condition: () -> Bool) async {
    for _ in 0 ..< 500 where !condition() {
        try? await Task.sleep(for: .milliseconds(10))
    }
}

@MainActor
final class Scene {
    let window: ApplicationWindow
    let text = Scene.tile("Text")
    let files = Scene.tile("Files")
    let textTarget = Scene.tile("Text target")
    let refusingTarget = Scene.tile("Refusing target")
    let fileTarget = Scene.tile("File target")
    let empty = Scene.tile("Nothing")
    let textSource = DragSource()

    private static func tile(_ name: String) -> Label {
        let label = Label(name)
        label.setSizeRequest(width: 200, height: 100)
        return label
    }

    init(application: Application) {
        window = ApplicationWindow(application: application)

        textSource.setTextContent("Привет 🎉")
        observe(textSource, on: text)

        let fileSource = DragSource()
        var paths: [OpaquePointer?] = ["/usr", "/etc/hosts"].map { (path: String) in g_file_new_for_path(path) }
        let list = gdk_file_list_new_from_array(&paths, gsize(paths.count))
        paths.forEach { g_object_unref(gpointer($0)) }
        var value = GValue()
        g_value_init(&value, gdk_file_list_get_type())
        g_value_take_boxed(&value, UnsafeRawPointer(list))
        let content = gdk_content_provider_new_for_value(&value)
        gtk_drag_source_set_content(OpaquePointer(fileSource.pointer), content)
        g_object_unref(gpointer(content))
        g_value_unset(&value)
        observe(fileSource, on: files)

        let accepting = DropTarget.forText()
        accepting.onEnter { _, _ in events.append("enter") }
        accepting.onDrop { text in
            events.append("drop \(text ?? "nil")")
            return true
        }
        textTarget.addController(accepting)

        let refusing = DropTarget.forText()
        refusing.onDrop { _ in
            events.append("refused")
            return false
        }
        refusingTarget.addController(refusing)

        let acceptingFiles = DropTarget.forFiles()
        acceptingFiles.onDropFiles { urls in
            events.append("files \(urls.map(\.path).joined(separator: " "))")
            return true
        }
        fileTarget.addController(acceptingFiles)

        let rows = Box(orientation: .vertical, spacing: 20)
        for (left, right) in [(text, textTarget), (files, fileTarget), (empty, refusingTarget)] {
            let row = Box(orientation: .horizontal, spacing: 100)
            row.append(left)
            row.append(right)
            rows.append(row)
        }
        window.content = rows
    }

    private func observe(_ source: DragSource, on widget: Widget) {
        source.onDragBegin { [weak source] in events.append("begin \(source?.isDragging == true)") }
        source.onDragCancelled { events.append("cancelled") }
        source.onDragEnd { events.append("end") }
        widget.addController(source)
    }

    /// The middle of a widget on the screen. There is no window manager, so the
    /// window's surface is at the origin.
    private func center(of widget: Widget) -> (x: Double, y: Double) {
        var middle = graphene_point_t(x: Float(widget.width) / 2, y: Float(widget.height) / 2)
        var point = graphene_point_t()
        _ = gtk_widget_compute_point(widget.widgetPointer, window.widgetPointer, &middle, &point)
        var x = 0.0
        var y = 0.0
        gtk_native_get_surface_transform(OpaquePointer(window.pointer), &x, &y)
        return (Double(point.x) + x, Double(point.y) + y)
    }

    /// Drags from the middle of one widget to that of another, and waits for the
    /// source to report the end.
    func drag(_ source: Widget, to target: Widget, with pointer: Pointer) async {
        events = []
        let from = center(of: source)
        let to = center(of: target)
        pointer.move(to: from)
        try? await Task.sleep(for: .milliseconds(50))
        pointer.press(true)
        try? await Task.sleep(for: .milliseconds(50))
        for step in 1 ... 20 {
            let part = Double(step) / 20
            pointer.move(to: (from.x + (to.x - from.x) * part, from.y + (to.y - from.y) * part))
            try? await Task.sleep(for: .milliseconds(10))
        }
        // The source's window learns what it is over from the X server.
        try? await Task.sleep(for: .milliseconds(150))
        pointer.press(false)
        await wait { events.contains("end") }
    }
}

@MainActor
func checkEverything(_ scene: Scene) async {
    guard let pointer = Pointer() else {
        return check("the XTEST library and an X display are there", false)
    }
    await wait { scene.textTarget.width > 0 }
    try? await Task.sleep(for: .milliseconds(300))

    await scene.drag(scene.text, to: scene.textTarget, with: pointer)
    check("text arrives at a target", events == ["begin true", "enter", "drop Привет 🎉", "end"])
    check("the drag is over", !scene.textSource.isDragging)

    await scene.drag(scene.files, to: scene.fileTarget, with: pointer)
    check("files arrive at a target", events == ["begin true", "files /usr /etc/hosts", "end"])

    await scene.drag(scene.text, to: scene.empty, with: pointer)
    check("a drop on nothing cancels the drag", events == ["begin true", "cancelled", "end"])

    await scene.drag(scene.text, to: scene.fileTarget, with: pointer)
    check("a target of another type gets nothing", events == ["begin true", "cancelled", "end"])

    await scene.drag(scene.text, to: scene.refusingTarget, with: pointer)
    // GDK reports a refused drop as cancelled on Wayland, but not on X11.
    check("a target can refuse", events.filter { $0 != "cancelled" } == ["begin true", "refused", "end"])

    await scene.drag(scene.text, to: scene.textTarget, with: pointer)
    check("the source can be dragged again", events.suffix(2) == ["drop Привет 🎉", "end"])
}

let app = Application(id: "io.github.makoni.DragProbe", flags: .nonUnique)
var scene: Scene?
app.onActivate {
    MainContext.task(after: .seconds(45)) {
        print("FAILED timed out - \(events)")
        exit(1)
    }
    let opened = Scene(application: app)
    scene = opened
    opened.window.present()
    Task { @MainActor in
        await checkEverything(opened)
        exit(failures == 0 ? 0 : 1)
    }
}
app.run()
#else
print("FAILED needs Linux")
#endif
