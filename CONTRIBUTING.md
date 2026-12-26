# Contributing to swift-adwaita

Thank you for your interest in contributing! This guide covers how to set up the project, run tests, and submit changes.

## Getting Started

### Prerequisites

- **Swift 6.3+** ([swiftly](https://swift-server.github.io/swiftly/) recommended for installing)
- **libadwaita 1.5+** development headers
- **Linux** (Ubuntu, Fedora, …) **or macOS 13+** (Apple Silicon recommended)

```bash
# Ubuntu/Debian
sudo apt install libadwaita-1-dev libgtksourceview-5-dev xvfb libxtst6

# Fedora
sudo dnf install libadwaita-devel gtksourceview5-devel xorg-x11-server-Xvfb libXtst

# macOS (Homebrew) — adwaita-icon-theme is required, Homebrew does
# not pull it in transitively and HeaderBar / Banner / dialog icons
# render empty without it.
brew install libadwaita gtksourceview5 adwaita-icon-theme pkgconf
```

### Building

```bash
swift build
```

### Running Tests

**Linux** — tests require a virtual display since they instantiate GTK widgets:

```bash
GDK_BACKEND=x11 xvfb-run -a swift test --no-parallel
```

`GDK_BACKEND=x11` matters in a Wayland session: without it GTK ignores the
virtual display and opens the test windows on your desktop.

**macOS** — tests need the Homebrew GSettings schemas exposed via `XDG_DATA_DIRS`
(otherwise libadwaita aborts with `No GSettings schemas are installed`):

```bash
XDG_DATA_DIRS=/opt/homebrew/share swift test --no-parallel
```

(Intel Macs: `/usr/local/share`.)

### Running the Demo App

Linux: `swift run DemoApp`. macOS: `XDG_DATA_DIRS=/opt/homebrew/share swift run DemoApp`.

### Why two test harnesses

On Linux the suite runs under **swift-testing** (`@Test` / `#expect`).
On macOS the same coverage runs under **XCTest** mirrors in
`Tests/AdwaitaTests/macOS/`. swift-testing's per-test autorelease pool
transitions on Apple platforms corrupt memory after `gtk_init` registers
Cocoa CFRunLoop callbacks, so the swift-testing files are gated
`#if !os(macOS)` and the XCTest mirrors are gated `#if os(macOS)`.

When you add a new test, write it as a swift-testing case under
`Tests/AdwaitaTests/<Name>Tests.swift` first (the Linux path is
canonical), then add a one-to-one XCTest mirror under
`Tests/AdwaitaTests/macOS/<Name>XCTests.swift`. The conventions:

- `@Suite struct FooTests` ↔ `final class FooXCTests: XCTestCase`
- `@Test @MainActor func name()` ↔ `@MainActor func test_name()`
- `#expect(expr)` ↔ `XCTAssertTrue(expr)` (and `XCTAssertNil`/`XCTAssertNotNil` for nil checks)
- `try #require(x)` ↔ `try XCTUnwrap(x)`
- `#expect(throws:)` ↔ `XCTAssertThrowsError` (sync) or `do/catch` + `XCTFail` (async)
- `XCTestCase` shadows `NSObject.isSubclass(of:)`, so use the `isAdwSubclass` helper from `TestHelpers.swift` for type hierarchy checks.
- Tests that iterate the GLib main loop (`MainContext.task` / `pump` / `drainPending` / `spinMainLoop`) cannot run on macOS — they interleave with Cocoa CFRunLoop pool management and corrupt the pool. Keep them in the swift-testing file only and skip them in the XCTest mirror.

A working CI config for both is in `.github/workflows/ci.yml`.

## Project Structure

```
Sources/
  CAdwaita/          System library bridge (shim.h with version stubs)
  CGtkSource/        gtksourceview-5 system bridge
  GObjectSupport/    GObject lifecycle, signals, GVariant, GValue
  Adwaita/
    Generated/       Adwaita wrappers, first generated, then edited by hand
    GtkWidgets/      Hand-written GTK widget wrappers
    Documentation.docc/  DocC tutorials and guides
  DemoAppLib/        Demo gallery library: examples + helpers
  DemoApp/           Thin executable that calls DemoAppLib.runDemoApp()
Tests/
  AdwaitaTests/      swift-testing suite, gated #if !os(macOS)
  AdwaitaTests/macOS/ XCTest mirror suite, gated #if os(macOS)
Tools/
  AdwaitaCodeGen/    GIR parser + Swift generator the Adwaita wrappers started from
examples/
  macos/DemoApp/     Xcode project that wraps DemoAppLib as a .app bundle
```

## How to Contribute

### Bug Reports

Open an issue with:
- Swift version (`swift --version`)
- libadwaita version (`pkg-config --modversion libadwaita-1`)
- Operating system and version (Linux distribution / macOS release)
- Minimal reproduction code

### Adding a Widget Wrapper

1. Create a new file in `Sources/Adwaita/GtkWidgets/` (hand-written) or `Sources/Adwaita/Generated/` (if auto-generated)
2. Subclass `Widget` (for GTK/Adw widgets) or `GObjectRef` (for non-widget GObjects)
3. Add `@MainActor` and `public final class`
4. Expose properties as Swift get/set computed properties
5. Add signals using `SignalHelper.connect()` methods
6. Add a swift-testing test in `Tests/AdwaitaTests/<Name>Tests.swift` **and** an XCTest mirror in `Tests/AdwaitaTests/macOS/<Name>XCTests.swift` (see "Why two test harnesses" above)
7. Optionally add a demo example in `Sources/DemoAppLib/Examples/`

### Adding a Demo Example

1. Create a struct conforming to `DemoExample` in `Sources/DemoAppLib/Examples/Widgets/` or `Composite/`
2. Implement `name`, `id`, `category`, `sourceCode`, and `buildWidget()`
3. Register it in `allExamples` array in `Sources/DemoAppLib/DemoExample.swift`

### Version Compatibility

When wrapping APIs from newer libadwaita versions:

- **1.6+**: Use failable `init?()` with `guard AdwaitaVersion.isAtLeast(1, 6)`
- **1.7+/1.8+**: Same pattern with appropriate version
- Add C stubs in `Sources/CAdwaita/shim.h` under the appropriate `#if !ADW_CHECK_VERSION()` block
- For classes that override a non-failable parent init, use a fallback pattern with `static var isAvailable: Bool`

## Code Style

- **Imperative API** — no result builders, no declarative DSL, no SwiftUI patterns
- **@MainActor** on all widget classes
- **Fluent setters** return `Self` for chaining
- **Type-safe enums** (`CSSClass`, `IconName`, `SignalName`, `PropertyName`) over raw strings
- No docstrings on trivial property wrappers; document non-obvious behavior
- Tests use Swift Testing framework (`@Test`, `#expect`)

### Formatting

Enforced with the toolchain's `swift-format`, run in CI against the `swift:6.3`
image — that image's `swift-format` is the reference, so a local pass only means
something if your local version matches.

```sh
swift format lint --strict -r Sources/ Tests/     # what CI runs
swift format format -i -r Sources/ Tests/         # format in place
```

### Generated wrappers

`Sources/Adwaita/Generated/` started as the output of `Tools/AdwaitaCodeGen` and
has been edited by hand since: ownership fixes, version checks, typed API. **Do
not run the generator over it.** It would undo those edits, and its output no
longer compiles. Edit the files directly. To wrap a new class, run the generator
into another directory and use the result as a starting point.

### Examples in the documentation

CI type-checks the Swift examples in the README, the DocC articles and the demo's
"Show Code". Run the same check after `swift build`:

```sh
python3 Tools/CheckSnippets/check-snippets.py
```

## Submitting Changes

1. Fork the repository
2. Create a feature branch
3. Make your changes with tests (both swift-testing and XCTest mirror, see above)
4. Ensure tests pass on at least one platform locally:
   - Linux: `GDK_BACKEND=x11 xvfb-run -a swift test --no-parallel`
   - macOS: `XDG_DATA_DIRS=/opt/homebrew/share swift test --no-parallel`
5. Submit a pull request — CI will run the suite on Linux automatically.

## License

By contributing, you agree that your contributions will be licensed under the MIT License.
