// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

import CAdwaita
import GObjectSupport

/// A file chooser dialog for opening and saving files.
///
/// Wraps `GtkFileDialog` (GTK 4.10+). Two parallel APIs are provided:
///
/// - **Callback-based** (`open(parent:completion:)`, `save(...)`,
///   `selectFolder(...)`): the completion closure is invoked from the
///   GLib main loop, and works in every GTK app.
/// - **Async** (`open(parent:) async throws`, `save`, `selectFolder`):
///   the same dialogs for use in a `Task { @MainActor in … }`.
@MainActor
public final class FileDialog: GObjectRef {
    /// Creates a new file dialog.
    public init() {
        let ptr = gtk_file_dialog_new()!
        super.init(raw: UnsafeMutableRawPointer(ptr))
    }

    required init(raw pointer: UnsafeMutableRawPointer) {
        super.init(raw: pointer)
    }

    /// The title of the dialog.
    public var title: String? {
        get { gtk_file_dialog_get_title(opaquePointer).map { String(cString: $0) } }
        set { gtk_file_dialog_set_title(opaquePointer, newValue) }
    }

    /// Whether the dialog is modal.
    public var modal: Bool {
        get { gtk_file_dialog_get_modal(opaquePointer) != 0 }
        set { gtk_file_dialog_set_modal(opaquePointer, newValue ? 1 : 0) }
    }

    /// The initial file name suggestion (for save dialogs).
    public var initialName: String? {
        get { gtk_file_dialog_get_initial_name(opaquePointer).map { String(cString: $0) } }
        set { gtk_file_dialog_set_initial_name(opaquePointer, newValue) }
    }

    /// The path of the folder shown when the dialog opens.
    public var initialFolder: String? {
        get {
            guard let file = gtk_file_dialog_get_initial_folder(opaquePointer) else { return nil }
            return FileDialog.path(of: file)
        }
        set {
            let file = newValue.map { g_file_new_for_path($0)! }
            gtk_file_dialog_set_initial_folder(opaquePointer, file)
            if let file { g_object_unref(gpointer(file)) }
        }
    }

    /// The accept button label.
    public var acceptLabel: String? {
        get { gtk_file_dialog_get_accept_label(opaquePointer).map { String(cString: $0) } }
        set { gtk_file_dialog_set_accept_label(opaquePointer, newValue) }
    }

    /// Sets the file filters for this dialog.
    ///
    /// Example:
    /// ```swift
    /// dialog.setFilters([
    ///     FileFilter(name: "Swift files", suffixes: ["swift"]),
    ///     FileFilter(name: "All files", patterns: ["*"]),
    /// ])
    /// ```
    public func setFilters(_ filters: [FileFilter]) {
        let store = g_list_store_new(gtk_file_filter_get_type())!
        for filter in filters {
            g_list_store_append(store, gpointer(filter.pointer))
        }
        gtk_file_dialog_set_filters(opaquePointer, store)
        g_object_unref(gpointer(store))
    }

    /// Sets the default (initially selected) filter.
    public func setDefaultFilter(_ filter: FileFilter) {
        gtk_file_dialog_set_default_filter(opaquePointer, OpaquePointer(filter.pointer))
    }

    /// Opens the file dialog for selecting a file.
    ///
    /// Returns the selected file path, or `nil` if the user cancelled.
    /// Throws a `GLibError` if the underlying GTK call fails.
    ///
    /// ```swift
    /// let path = try await dialog.open(parent: window)
    /// if let path { print("Selected: \(path)") }
    /// ```
    public func open(parent: Widget?) async throws(GLibError) -> String? {
        try await FileDialog.retype {
            try await withCheckedThrowingContinuation { continuation in
                let box = DialogAsyncSupport.retainBox(continuation)
                gtk_file_dialog_open(
                    self.opaquePointer,
                    transientParentPointer(parent),
                    nil,
                    { source, result, userData in
                        FileDialog.finishPath(
                            userData: userData,
                            source: source,
                            result: result,
                            context: #function
                        ) { src, res, err in
                            gtk_file_dialog_open_finish(src, res, &err)
                        }
                    },
                    box
                )
            }
        }
    }

    /// Opens the file dialog for saving a file.
    ///
    /// Returns the selected save path, or `nil` if the user cancelled.
    /// Throws a `GLibError` on failure.
    public func save(parent: Widget?) async throws(GLibError) -> String? {
        try await FileDialog.retype {
            try await withCheckedThrowingContinuation { continuation in
                let box = DialogAsyncSupport.retainBox(continuation)
                gtk_file_dialog_save(
                    self.opaquePointer,
                    transientParentPointer(parent),
                    nil,
                    { source, result, userData in
                        FileDialog.finishPath(
                            userData: userData,
                            source: source,
                            result: result,
                            context: #function
                        ) { src, res, err in
                            gtk_file_dialog_save_finish(src, res, &err)
                        }
                    },
                    box
                )
            }
        }
    }

    /// Opens the file dialog for selecting a folder.
    ///
    /// Returns the selected folder path, or `nil` if the user cancelled.
    /// Throws a `GLibError` on failure.
    public func selectFolder(parent: Widget?) async throws(GLibError) -> String? {
        try await FileDialog.retype {
            try await withCheckedThrowingContinuation { continuation in
                let box = DialogAsyncSupport.retainBox(continuation)
                gtk_file_dialog_select_folder(
                    self.opaquePointer,
                    transientParentPointer(parent),
                    nil,
                    { source, result, userData in
                        FileDialog.finishPath(
                            userData: userData,
                            source: source,
                            result: result,
                            context: #function
                        ) { src, res, err in
                            gtk_file_dialog_select_folder_finish(src, res, &err)
                        }
                    },
                    box
                )
            }
        }
    }

    /// Opens the file dialog for selecting a file.
    ///
    /// The completion closure runs on the main actor when the dialog
    /// closes. `.success(nil)` indicates user cancellation; `.success(path)`
    /// carries the selected absolute path; `.failure` wraps a non-cancel
    /// `GLibError`.
    public func open(
        parent: Widget?,
        completion: @escaping @MainActor (Result<String?, GLibError>) -> Void
    ) {
        let box = DialogAsyncSupport.retainBox(completion)
        gtk_file_dialog_open(
            opaquePointer,
            transientParentPointer(parent),
            nil,
            { source, result, userData in
                FileDialog.finishPathCallback(
                    userData: userData,
                    source: source,
                    result: result
                ) { src, res, err in
                    gtk_file_dialog_open_finish(src, res, &err)
                }
            },
            box
        )
    }

    /// Opens the file dialog for selecting several files.
    ///
    /// `.success` carries the selected paths, none if the user cancelled. Files
    /// without a local path are left out.
    public func openMultiple(
        parent: Widget?,
        completion: @escaping @MainActor (Result<[String], GLibError>) -> Void
    ) {
        gtk_file_dialog_open_multiple(
            opaquePointer,
            transientParentPointer(parent),
            nil,
            { source, result, userData in
                let box = DialogAsyncSupport.takeBox(
                    userData,
                    as: (@MainActor (Result<[String], GLibError>) -> Void).self,
                    context: #function
                )
                var outcome: Result<[String], GLibError> = .success([])
                if let source, let result {
                    var error: UnsafeMutablePointer<GError>?
                    if let files = gtk_file_dialog_open_multiple_finish(OpaquePointer(source), result, &error) {
                        outcome = .success(FileDialog.paths(consuming: files))
                    } else if let error {
                        if DialogAsyncSupport.isDismissed(error) {
                            g_error_free(error)
                        } else {
                            outcome = .failure(GLibError(consuming: error))
                        }
                    }
                }
                MainActor.assumeIsolated { box.closure(outcome) }
            },
            DialogAsyncSupport.retainBox(completion)
        )
    }

    /// Opens the file dialog for selecting several files.
    ///
    /// Returns the selected paths, none if the user cancelled. Files without a
    /// local path are left out. Throws a `GLibError` on failure.
    public func openMultiple(parent: Widget?) async throws(GLibError) -> [String] {
        let result = await withCheckedContinuation { continuation in
            openMultiple(parent: parent) { continuation.resume(returning: $0) }
        }
        return try result.get()
    }

    /// Opens the file dialog for saving a file.
    ///
    /// Callback semantics match `open(parent:completion:)`.
    public func save(
        parent: Widget?,
        completion: @escaping @MainActor (Result<String?, GLibError>) -> Void
    ) {
        let box = DialogAsyncSupport.retainBox(completion)
        gtk_file_dialog_save(
            opaquePointer,
            transientParentPointer(parent),
            nil,
            { source, result, userData in
                FileDialog.finishPathCallback(
                    userData: userData,
                    source: source,
                    result: result
                ) { src, res, err in
                    gtk_file_dialog_save_finish(src, res, &err)
                }
            },
            box
        )
    }

    /// Opens the file dialog for selecting a folder.
    ///
    /// Callback semantics match `open(parent:completion:)`.
    public func selectFolder(
        parent: Widget?,
        completion: @escaping @MainActor (Result<String?, GLibError>) -> Void
    ) {
        let box = DialogAsyncSupport.retainBox(completion)
        gtk_file_dialog_select_folder(
            opaquePointer,
            transientParentPointer(parent),
            nil,
            { source, result, userData in
                FileDialog.finishPathCallback(
                    userData: userData,
                    source: source,
                    result: result
                ) { src, res, err in
                    gtk_file_dialog_select_folder_finish(src, res, &err)
                }
            },
            box
        )
    }
}

extension FileDialog {
    nonisolated static func path(of file: OpaquePointer) -> String? {
        guard let path = g_file_get_path(file) else { return nil }
        defer { g_free(path) }
        return String(cString: path)
    }

    /// The paths of the files in a `GListModel` of `GFile`, which is released.
    nonisolated static func paths(consuming files: OpaquePointer) -> [String] {
        defer { g_object_unref(gpointer(files)) }
        return (0 ..< g_list_model_get_n_items(files)).compactMap { index in
            guard let file = g_list_model_get_item(files, index) else { return nil }
            defer { g_object_unref(file) }
            return path(of: OpaquePointer(file))
        }
    }
}

private extension FileDialog {
    static func retype<T>(_ operation: () async throws -> T) async throws(GLibError) -> T {
        do {
            return try await operation()
        } catch let error as GLibError {
            throw error
        } catch {
            preconditionFailure("FileDialog continuation threw non-GLibError: \(error)")
        }
    }

    static func finishPath(
        userData: UnsafeMutableRawPointer?,
        source: UnsafeMutablePointer<GObject>?,
        result: OpaquePointer?,
        context: StaticString,
        finish: (OpaquePointer, OpaquePointer, inout UnsafeMutablePointer<GError>?) -> OpaquePointer?
    ) {
        let continuation = DialogAsyncSupport.takeBox(
            userData,
            as: CheckedContinuation<String?, any Error>.self,
            context: context
        ).closure
        guard let source, let result else {
            continuation.resume(returning: nil)
            return
        }
        var error: UnsafeMutablePointer<GError>?
        let file = finish(OpaquePointer(source), result, &error)
        if let file {
            let cPath = g_file_get_path(file)
            let path = cPath.map { String(cString: $0) }
            if let cPath { g_free(gpointer(mutating: cPath)) }
            g_object_unref(gpointer(file))
            continuation.resume(returning: path)
        } else if let error {
            if DialogAsyncSupport.isDismissed(error) {
                g_error_free(error)
                continuation.resume(returning: nil)
            } else {
                continuation.resume(throwing: GLibError(consuming: error))
            }
        } else {
            continuation.resume(returning: nil)
        }
    }

    static func finishPathCallback(
        userData: UnsafeMutableRawPointer?,
        source: UnsafeMutablePointer<GObject>?,
        result: OpaquePointer?,
        finish: (OpaquePointer, OpaquePointer, inout UnsafeMutablePointer<GError>?) -> OpaquePointer?
    ) {
        let box = DialogAsyncSupport.takeBox(
            userData,
            as: (@MainActor (Result<String?, GLibError>) -> Void).self,
            context: #function
        )
        guard let source, let result else {
            MainActor.assumeIsolated { box.closure(.success(nil)) }
            return
        }
        var error: UnsafeMutablePointer<GError>?
        let file = finish(OpaquePointer(source), result, &error)
        let callResult: Result<String?, GLibError>
        if let file {
            let cPath = g_file_get_path(file)
            let path = cPath.map { String(cString: $0) }
            if let cPath { g_free(gpointer(mutating: cPath)) }
            g_object_unref(gpointer(file))
            callResult = .success(path)
        } else if let error {
            if DialogAsyncSupport.isDismissed(error) {
                g_error_free(error)
                callResult = .success(nil)
            } else {
                callResult = .failure(GLibError(consuming: error))
            }
        } else {
            callResult = .success(nil)
        }
        MainActor.assumeIsolated { box.closure(callResult) }
    }
}
