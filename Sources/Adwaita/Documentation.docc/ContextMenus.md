# Context Menus

Use popovers and actions for contextual commands.

## Menu button menus

For toolbar or row menus, use ``MenuButton`` with ``GMenuRef``:

```swift
let menu = GMenuRef()
menu.append("Rename", action: "win.rename")
menu.append("Delete", action: "win.delete")

let button = MenuButton()
button.iconName = "open-menu-symbolic"
button.setMenuModel(menu)
```

## Right-click context menu

Use ``PopoverMenu`` with `Widget.onRightClick` for a custom
context menu:

```swift
let popover = PopoverMenu(model: menu)

// `targetWidget` owns the click gesture, so capture it weakly
targetWidget.onRightClick { [weak targetWidget] x, y in
    guard let targetWidget else { return }
    // Parents the popover to `targetWidget` and points it at the click.
    popover.present(from: targetWidget, x: Int(x), y: Int(y))
}
```

## Keep menu actions explicit

Prefer action-based menus over ad-hoc closures hidden inside view code. That
keeps keyboard shortcuts, menu buttons, and context menus all pointing at the
same command implementation.
