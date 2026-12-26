// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

import CAdwaita
import GObjectSupport

/// A vertical list of selectable rows.
///
/// Wraps `GtkListBox`. For Adwaita-styled lists, combine with
/// `PreferencesGroup` or add the `"boxed-list"` CSS class.
///
/// ```swift
/// let list = ListBox()
/// list.selectionMode = GTK_SELECTION_SINGLE
/// list.addCssClass("boxed-list")
/// list.append(Label("First row"))
/// list.append(Label("Second row"))
/// list.append(Label("Third row"))
///
/// list.onRowSelected { row in
///     print("Selected row index: \(row.index)")
/// }
/// ```
@MainActor
public final class ListBox: Widget, Container {
    override public class var gtkType: GType {
        gtk_list_box_get_type()
    }

    /// Creates a new list box.
    public init() {
        let ptr = gtk_list_box_new()!
        super.init(raw: UnsafeMutableRawPointer(ptr))
    }

    required init(raw pointer: UnsafeMutableRawPointer) {
        super.init(raw: pointer)
    }

    /// Appends a child widget as a new row at the end of the list.
    ///
    /// - Parameter child: The widget to add to the list.
    public func append(_ child: Widget) {
        gtk_list_box_append(opaquePointer, child.widgetPointer)
    }

    /// Prepends a child widget as a new row at the beginning of the list.
    ///
    /// - Parameter child: The widget to add to the list.
    public func prepend(_ child: Widget) {
        gtk_list_box_prepend(opaquePointer, child.widgetPointer)
    }

    /// Removes a row from the list.
    ///
    /// - Parameter child: The row to remove, or the widget that was appended,
    ///   prepended or inserted: GTK wraps such a widget in a `GtkListBoxRow`,
    ///   and that row is what gets removed.
    public func remove(_ child: Widget) {
        let listBox = UnsafeMutableRawPointer(opaquePointer)
        var row = child.widgetPointer
        // gtk_list_box_remove only accepts the list box's own children, the
        // rows; given the widget inside one, it warns and removes nothing.
        if let parent = gtk_widget_get_parent(row),
            UnsafeMutableRawPointer(parent) != listBox,
            g_type_check_instance_is_a(
                UnsafeMutableRawPointer(parent).assumingMemoryBound(to: GTypeInstance.self),
                gtk_list_box_row_get_type()
            ) != 0,
            gtk_widget_get_parent(parent).map({ UnsafeMutableRawPointer($0) }) == listBox
        {
            row = parent
        }
        gtk_list_box_remove(opaquePointer, row)
    }

    /// Inserts a child widget as a row at the given position.
    ///
    /// - Parameters:
    ///   - child: The widget to insert.
    ///   - position: The zero-based index at which to insert the row. Use `-1` to append.
    public func insert(_ child: Widget, position: Int) {
        gtk_list_box_insert(opaquePointer, child.widgetPointer, Int32(position))
    }

    /// Removes all rows.
    public func removeAll() {
        gtk_list_box_remove_all(opaquePointer)
    }

    /// The selection mode.
    public var selectionMode: GtkSelectionMode {
        get { gtk_list_box_get_selection_mode(opaquePointer) }
        set { gtk_list_box_set_selection_mode(opaquePointer, newValue) }
    }

    /// Whether to show separators between rows.
    public var showSeparators: Bool {
        get { gtk_list_box_get_show_separators(opaquePointer) != 0 }
        set { gtk_list_box_set_show_separators(opaquePointer, newValue ? 1 : 0) }
    }

    /// Whether to activate rows on single click.
    public var activateOnSingleClick: Bool {
        get { gtk_list_box_get_activate_on_single_click(opaquePointer) != 0 }
        set { gtk_list_box_set_activate_on_single_click(opaquePointer, newValue ? 1 : 0) }
    }

    /// Deselects all rows.
    public func unselectAll() {
        gtk_list_box_unselect_all(opaquePointer)
    }

    /// Selects all rows.
    public func selectAll() {
        gtk_list_box_select_all(opaquePointer)
    }

    /// Emitted when a row is activated by double-click or keyboard.
    ///
    /// - Parameter handler: A closure that receives the activated ``ListBoxRow``.
    /// - Returns: A `SignalConnection` that can be used to disconnect the handler.
    @discardableResult
    public func onRowActivated(_ handler: @escaping @MainActor (ListBoxRow) -> Void) -> SignalConnection {
        SignalHelper.connectPointer(self, signal: .rowActivated) { (ptr: OpaquePointer) in
            handler(ListBoxRow(borrowing: UnsafeMutableRawPointer(ptr)))
        }
    }

    /// Emitted when the selected row changes.
    ///
    /// The handler receives `nil` when the selection is cleared — for
    /// example after `removeAll()` or `unselectAll()`. Earlier versions
    /// of this binding passed a non-optional ``ListBoxRow``, which
    /// wrapped NULL as a Swift `OpaquePointer` with address 0 and
    /// produced a flood of `G_IS_OBJECT` criticals as soon as the
    /// handler touched it.
    ///
    /// - Parameter handler: A closure that receives the newly selected
    ///   ``ListBoxRow``, or `nil` if no row is currently selected.
    /// - Returns: A `SignalConnection` that can be used to disconnect the handler.
    @discardableResult
    public func onRowSelected(_ handler: @escaping @MainActor (ListBoxRow?) -> Void) -> SignalConnection {
        SignalHelper.connectOptionalPointer(self, signal: .rowSelected) { (ptr: OpaquePointer?) in
            guard let ptr else {
                handler(nil)
                return
            }
            handler(ListBoxRow(borrowing: UnsafeMutableRawPointer(ptr)))
        }
    }

    /// Selects the row at the given index.
    ///
    /// Does nothing if the index is out of bounds.
    ///
    /// - Parameter index: The zero-based index of the row to select.
    public func selectRow(at index: Int) {
        guard let row = gtk_list_box_get_row_at_index(opaquePointer, Int32(index)) else { return }
        gtk_list_box_select_row(opaquePointer, row)
    }

    /// Deselects the row at the given index.
    public func unselectRow(at index: Int) {
        guard let row = gtk_list_box_get_row_at_index(opaquePointer, Int32(index)) else { return }
        gtk_list_box_unselect_row(opaquePointer, row)
    }

    /// Returns the row at the given index, or nil if out of bounds.
    public func rowAt(_ index: Int) -> ListBoxRow? {
        guard let row = gtk_list_box_get_row_at_index(opaquePointer, Int32(index)) else { return nil }
        return ListBoxRow(borrowing: UnsafeMutableRawPointer(row))
    }

    /// The currently selected row, or nil.
    public var selectedRow: ListBoxRow? {
        guard let row = gtk_list_box_get_selected_row(opaquePointer) else { return nil }
        return ListBoxRow(borrowing: UnsafeMutableRawPointer(row))
    }

    /// Placeholder widget shown when the list is empty.
    public func setPlaceholder(_ widget: Widget?) {
        gtk_list_box_set_placeholder(opaquePointer, widget?.widgetPointer)
    }

    /// Sets a sort function for automatic row ordering.
    ///
    /// The closure receives two rows and returns a negative value if the first
    /// should come before the second, positive if after, 0 if equal.
    public func setSortFunc(_ compare: @escaping @MainActor (ListBoxRow, ListBoxRow) -> Int) {
        let box = Unmanaged.passRetained(PublicClosureBox(compare)).toOpaque()
        gtk_list_box_set_sort_func(
            opaquePointer,
            { row1, row2, userData -> Int32 in
                guard let userData, let row1, let row2 else { return 0 }
                let box = Unmanaged<PublicClosureBox<@MainActor (ListBoxRow, ListBoxRow) -> Int>>
                    .fromOpaque(userData).takeUnretainedValue()
                return MainActor.assumeIsolated {
                    Int32(
                        box.closure(
                            ListBoxRow(borrowing: UnsafeMutableRawPointer(row1)),
                            ListBoxRow(borrowing: UnsafeMutableRawPointer(row2))
                        ).signum())
                }
            },
            box,
            { userData in
                scheduleDeferredBoxRelease(userData)
            }
        )
    }

    /// Clears the sort function, restoring insertion order.
    public func clearSortFunc() {
        gtk_list_box_set_sort_func(opaquePointer, nil, nil, nil)
    }

    /// Sets a filter function to control which rows are visible.
    ///
    /// The closure receives a row and returns `true` to show it, `false` to hide it.
    public func setFilterFunc(_ filter: @escaping @MainActor (ListBoxRow) -> Bool) {
        let box = Unmanaged.passRetained(PublicClosureBox(filter)).toOpaque()
        gtk_list_box_set_filter_func(
            opaquePointer,
            { row, userData -> Int32 in
                guard let userData, let row else { return 1 }
                let box = Unmanaged<PublicClosureBox<@MainActor (ListBoxRow) -> Bool>>
                    .fromOpaque(userData).takeUnretainedValue()
                return MainActor.assumeIsolated {
                    box.closure(ListBoxRow(borrowing: UnsafeMutableRawPointer(row))) ? 1 : 0
                }
            },
            box,
            { userData in
                scheduleDeferredBoxRelease(userData)
            }
        )
    }

    /// Clears the filter function, showing all rows.
    public func clearFilterFunc() {
        gtk_list_box_set_filter_func(opaquePointer, nil, nil, nil)
    }

    /// Re-evaluates the sort function for all rows.
    public func invalidateSort() {
        gtk_list_box_invalidate_sort(opaquePointer)
    }

    /// Re-evaluates the filter function for all rows.
    public func invalidateFilter() {
        gtk_list_box_invalidate_filter(opaquePointer)
    }

    /// Sets a header function for grouping rows.
    ///
    /// The closure receives the current row and the row before it (nil for
    /// the first row). Call `row.setHeader(widget)` to add a header above
    /// the row, or `row.setHeader(nil)` to remove it.
    public func setHeaderFunc(_ update: @escaping @MainActor (ListBoxRow, ListBoxRow?) -> Void) {
        let box = Unmanaged.passRetained(PublicClosureBox(update)).toOpaque()
        gtk_list_box_set_header_func(
            opaquePointer,
            { row, before, userData in
                guard let userData, let row else { return }
                let box = Unmanaged<PublicClosureBox<@MainActor (ListBoxRow, ListBoxRow?) -> Void>>
                    .fromOpaque(userData).takeUnretainedValue()
                MainActor.assumeIsolated {
                    let beforeRow: ListBoxRow? = before.map { ListBoxRow(borrowing: UnsafeMutableRawPointer($0)) }
                    box.closure(
                        ListBoxRow(borrowing: UnsafeMutableRawPointer(row)),
                        beforeRow
                    )
                }
            },
            box,
            { userData in
                scheduleDeferredBoxRelease(userData)
            }
        )
    }

    /// Clears the header function.
    public func clearHeaderFunc() {
        gtk_list_box_set_header_func(opaquePointer, nil, nil, nil)
    }

    /// Re-evaluates the header function for all rows.
    public func invalidateHeaders() {
        gtk_list_box_invalidate_headers(opaquePointer)
    }

    /// The index of the currently selected row, or nil if none is selected.
    public var selectedIndex: Int? {
        guard let row = gtk_list_box_get_selected_row(opaquePointer) else { return nil }
        let idx = gtk_list_box_row_get_index(row)
        return idx >= 0 ? Int(idx) : nil
    }
}
