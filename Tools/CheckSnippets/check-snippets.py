#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# SPDX-FileCopyrightText: 2026 Sergey Armodin
"""Type-checks the Swift examples in the documentation against the library.

Covers README.md, the DocC articles, and the `sourceCode` the demo shows. Run it
after `swift build`, from the repository root:

    python3 Tools/CheckSnippets/check-snippets.py

Every example becomes the body of a function of its own. Names it uses without
declaring them (`window`, `label`, …) come from Prelude.swift. To leave out an
example that is not a complete statement, put `<!-- snippet: skip -->` on the
line before it.
"""

import pathlib
import re
import shlex
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
SKIP = "<!-- snippet: skip -->"
TOP_LEVEL = re.compile(r"^(@main|extension |public )", re.M)


def markdown_snippets(path):
    lines = path.read_text().split("\n")
    index = 0
    while index < len(lines):
        if lines[index].strip() == "```swift":
            start = index + 1
            end = next(i for i in range(start, len(lines)) if lines[i].strip() == "```")
            before = next((l for l in reversed(lines[:index]) if l.strip()), "")
            if before.strip() != SKIP:
                yield start + 1, "\n".join(lines[start:end])
            index = end
        index += 1


def demo_snippets(path):
    text = path.read_text()
    match = re.search(r'let sourceCode = """\n(.*?)\n( *)"""', text, re.S)
    if match:
        line = text[: match.start(1)].count("\n") + 1
        code = re.sub(f"^{match.group(2)}", "", match.group(1), flags=re.M)
        # The escapes of a Swift string literal.
        yield line, re.sub(r"\\(.)", lambda m: {"n": "\n"}.get(m.group(1), m.group(1)), code)


def wrap(number, source, line, code):
    imports = "import Adwaita\nimport CAdwaita\nimport Foundation\n"
    location = f'#sourceLocation(file: "{source}", line: {line})\n'
    # Blank an import rather than drop it, to keep the line numbers.
    code = re.sub(r"^import .*$", "", code, flags=re.M)
    if TOP_LEVEL.search(code):
        return imports + location + code.replace("@main\n", "\n") + "\n"
    # Only as asynchronous as the example: `launch()` means another overload in
    # an async function.
    effects = " async throws" if "await " in code else " throws"
    return imports + f"@MainActor func snippet{number}(){effects} {{\n{location}{code}\n}}\n"


def main():
    sources = [(ROOT / "README.md", markdown_snippets)]
    sources += [(p, markdown_snippets) for p in sorted((ROOT / "Sources/Adwaita/Documentation.docc").glob("*.md"))]
    sources += [(p, demo_snippets) for p in sorted((ROOT / "Sources/DemoAppLib/Examples").rglob("*.swift"))]

    build = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ROOT / ".build/debug")
    cflags = shlex.split(
        subprocess.run(
            ["pkg-config", "--cflags", "libadwaita-1", "gtksourceview-5"], check=True, capture_output=True, text=True
        ).stdout
    )
    command = ["swiftc", "-typecheck", "-swift-version", "6", "-parse-as-library", "-suppress-warnings", "-wmo"]
    command += ["-module-name", "Snippets"]
    # Swift 6.3 puts the modules in a directory of their own, 6.4 does not.
    command += ["-I", str(build), "-I", str(build / "Modules")]
    for module in ("CAdwaita", "CGtkSource"):
        command += ["-Xcc", f"-fmodule-map-file={ROOT}/Sources/{module}/module.modulemap"]
    for flag in cflags:
        command += ["-Xcc", flag]

    with tempfile.TemporaryDirectory() as directory:
        directory = pathlib.Path(directory)
        files = [ROOT / "Tools/CheckSnippets/Prelude.swift"]
        for source, extract in sources:
            for line, code in extract(source):
                if "swift-tools-version" in code or re.match(r"\s*(dependencies: \[|\.package)", code):
                    continue
                file = directory / f"Snippet{len(files)}.swift"
                file.write_text(wrap(len(files), source.relative_to(ROOT), line, code))
                files.append(file)
        result = subprocess.run(command + [str(f) for f in files], capture_output=True, text=True, cwd=ROOT)

    errors = sorted(set(re.findall(r"^\S+:\d+:\d+: error: .*$", result.stderr, re.M)))
    print("\n".join(errors))
    print(f"{len(files) - 1} examples checked, {len(errors)} errors")
    if result.returncode and not errors:
        print(result.stderr[-4000:])
    sys.exit(1 if result.returncode else 0)


if __name__ == "__main__":
    main()
