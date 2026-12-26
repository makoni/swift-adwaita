// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

import Adwaita
import CAdwaita
import Foundation

// Checks that Swift concurrency works while `Application.run()` is running.
// Prints one line per check, and exits with 0 only if every one passed.

nonisolated(unsafe) var failures = 0

@MainActor
func check(_ name: String, _ passed: Bool) {
    print(passed ? "ok" : "FAILED", name)
    if !passed { failures += 1 }
}

@MainActor
func checkEverything() async {
    check("a main-actor task runs on the main thread", pthread_equal(pthread_self(), mainThread) != 0)

    let clock = ContinuousClock()
    let start = clock.now
    try? await Task.sleep(for: .milliseconds(50))
    check("Task.sleep returns", clock.now - start >= .milliseconds(50))

    let value = await Task.detached { await MainContext.run { 42 } }.value
    check("MainContext.run returns to a detached task", value == 42)
    await MainContext.yield()
    await MainContext.sleep(for: .milliseconds(5))
    check("MainContext.yield and sleep return", true)

    // An object whose last reference goes on another thread is freed.
    let finalized = UnsafeMutablePointer<Bool>.allocate(capacity: 1)
    finalized.initialize(to: false)
    defer { finalized.deallocate() }
    do {
        let menu = GMenuRef()
        g_object_weak_ref(
            menu.gobjectPointer, { data, _ in data?.assumingMemoryBound(to: Bool.self).pointee = true }, finalized)
        Task.detached { [menu] in
            try? await Task.sleep(for: .milliseconds(20))
            _ = menu
        }
    }
    check("the detached task holds the object", !finalized.pointee)
    for _ in 0 ..< 100 where !finalized.pointee {
        try? await Task.sleep(for: .milliseconds(10))
    }
    check("an object last released on another thread is freed", finalized.pointee)

    // A GTK handler that runs a nested loop, as a modal call does. (In a task
    // it could not: the main queue runs one item at a time.)
    let nestedRan = await withCheckedContinuation { continuation in
        MainContext.task {
            var ran = false
            Task { @MainActor in ran = true }
            let deadline = clock.now + .seconds(2)
            while !ran, clock.now < deadline {
                g_main_context_iteration(nil, 0)
            }
            continuation.resume(returning: ran)
        }
    }
    check("a nested main loop runs tasks", nestedRan)

    let label = Label("clipboard")
    label.clipboard.setText("текст")
    check("an async GTK call returns", await label.clipboard.readText() == "текст")

    // The loop sleeps while there is nothing to do.
    var before = timespec()
    var after = timespec()
    clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &before)
    try? await Task.sleep(for: .milliseconds(400))
    clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &after)
    let used = Double(after.tv_sec - before.tv_sec) + Double(after.tv_nsec - before.tv_nsec) / 1e9
    check("an idle loop does not spin (\(Int(used * 1000)) ms CPU in 400 ms)", used < 0.2)
}

let mainThread = pthread_self()
let app = Application(id: "io.github.makoni.MainLoopProbe", flags: .nonUnique)
var earlyTaskRan = false
Task { @MainActor in earlyTaskRan = true }

app.onActivate {
    app.hold()
    MainContext.task(after: .seconds(15)) {
        print("FAILED timed out")
        exit(1)
    }
    Task { @MainActor in
        await checkEverything()
        check("a task made before run() has run", earlyTaskRan)
        app.release()
        app.quit()
    }
}
app.run()
exit(failures == 0 ? 0 : 1)
