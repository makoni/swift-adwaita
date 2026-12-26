// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

// What the examples in the documentation take for granted. An example that
// declares one of these names itself shadows it. Never run, only type-checked.

import Adwaita
import CAdwaita
import Foundation

@MainActor let app = Application(id: "com.example.App")
@MainActor let window = ApplicationWindow(application: app)
@MainActor let mainWindow = window

@MainActor let widget: Widget = Label("")
@MainActor let targetWidget = widget
@MainActor let sourceWidget = widget
@MainActor let parentWidget = widget
@MainActor let parent = widget
@MainActor let root = widget
@MainActor let page = widget
@MainActor let page1 = widget
@MainActor let page2 = widget
@MainActor let card1 = widget
@MainActor let card2 = widget
@MainActor let videoWidget = widget
@MainActor let contentWidget = widget
@MainActor let contentBox = widget
@MainActor let sidebar = widget
@MainActor let sidebarContent = widget
@MainActor let mainContent = widget
@MainActor let mainView = widget
@MainActor let detailPanel = widget
@MainActor let container = widget
@MainActor let problemRow = widget

@MainActor let box = Box()
@MainActor let label = Label("")
@MainActor let status = Label("")
@MainActor let statusLabel = Label("")
@MainActor let pathLabel = Label("")
@MainActor let codeBlock = Label("")
@MainActor let button = Button(label: "")
@MainActor let openButton = button
@MainActor let saveButton = button
@MainActor let exportButton = button
@MainActor let incrementBtn = button
@MainActor let decrementBtn = button
@MainActor let resetBtn = button
@MainActor let sortDescButton = button
@MainActor let listBox = ListBox()
@MainActor let list = listBox
@MainActor let headerBar = HeaderBar()
@MainActor let searchBar = SearchBar()
@MainActor let searchEntry = SearchEntry()
@MainActor let editor = TextView()
@MainActor let picture = Picture()
@MainActor let banner = Banner(title: "")
@MainActor let toast = Toast(title: "")
@MainActor let overlay = ToastOverlay()
@MainActor let progress = ProgressBar()
@MainActor let scrolledWindow = ScrolledWindow()
@MainActor let navView = NavigationView()
@MainActor let rootPage = NavigationPage(child: widget, title: "")
@MainActor let menu = GMenuRef()
@MainActor let bp = Breakpoint.maxWidth(500)
@MainActor let animation = TimedAnimation(
    widget: widget, from: 0, to: 1, duration: 1, target: CallbackAnimationTarget { _ in })
@MainActor let spring = SpringAnimation(
    widget: widget, from: 0, to: 1, springParams: SpringParams(dampingRatio: 1, mass: 1, stiffness: 1),
    target: CallbackAnimationTarget { _ in })
@MainActor let sourceModel = StringList([])
@MainActor let selection = NoSelection(model: sourceModel)
@MainActor let sizeFactory = SignalListItemFactory()

let url = URL(fileURLWithPath: "/")
let css = ""
let code = "en"
let selectedLanguageCode = code
let appID = "com.example.App"
let userVisibleTitle = ""
let userVisibleMessage = ""
let noteTitle = ""
let items = [""]
let rootItems = items
let children = items
let pixels: [UInt8] = []
let n = 1
let count = 1
let stillLoading = false

final class FindWindow {
    var isActive: Bool { false }
    func presentFindBar() {}
}
@MainActor let openWindows: [FindWindow] = []

func localeDirectory() -> String? { nil }
func expensiveExport() -> Int { 0 }
func export(to path: String) {}
func saveDocument() {}
func log(_ message: String) {}
@MainActor func fruit(of item: GObjectRef) -> String { "" }
@MainActor func makeEditor(title: String, languageID: SourceLanguageID, text: String, wrapMode: GtkWrapMode) -> Widget {
    widget
}

extension Bundle {
    static var module: Bundle { .main }
}
