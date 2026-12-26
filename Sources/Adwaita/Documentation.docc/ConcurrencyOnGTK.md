# Concurrency on GTK

Use Swift tasks in a GTK app, and `MainContext` where GLib's scheduling matters.

## Tasks work inside signal handlers

A GTK app runs GLib's main loop, and Swift's main actor runs on the dispatch
main queue. `Application.run()` connects the two, so main-actor tasks,
`Task.sleep` and the `async` APIs work in signal handlers:

```swift
exportButton.onClicked { [weak window, weak status] in
    Task { @MainActor in
        guard let path = try await FileDialog().save(parent: window) else { return }
        await Task.detached { export(to: path) }.value
        status?.text = "Exported"
    }
}
```

Widgets belong to the main actor. Do slow work in a detached task or an actor,
and come back to touch them.

If you run a GLib main loop without an ``Application``, call
`MainContext.serveMainActor()` once, on the main thread, before you start it.

> Note: The main queue runs one task at a time. A task that itself runs a
> nested main loop holds the others up until it returns. `await` instead.

## One-shot and delayed work

`MainContext` schedules a closure through GLib. By default it runs once the loop
is idle, after pending input and drawing:

```swift
MainContext.task {
    statusLabel.text = "Saved"
}

MainContext.task(after: .seconds(1)) {
    banner.revealed = false
}
```

The closure is synchronous. For code that awaits, use a `Task`.

## Repeating work

```swift
MainContext.task(every: .milliseconds(250)) {
    progress.pulse()
    return stillLoading
}
```

Return `true` to keep the task scheduled, `false` to stop it.

## Dialogs and async APIs

Dialogs, the clipboard and ``UriLauncher`` have an `async` form and a callback
form. They do the same thing; pick whichever reads better.

See <doc:WorkingWithDialogs> for concrete file-dialog patterns.
