// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 Sergey Armodin

import Foundation

// usage: AdwaitaCodeGen <output directory> [Adw-1.gir]
//
// The output is a starting point for wrapping new classes. The files in
// Sources/Adwaita/Generated have been edited by hand since they were generated
// (ownership, version checks, typed API), so this refuses to write there.
let arguments = CommandLine.arguments
guard arguments.count > 1 else {
    print("usage: \(arguments[0]) <output directory> [Adw-1.gir]")
    exit(2)
}
let outputDir = arguments[1]
let girPath = arguments.count > 2 ? arguments[2] : "/usr/share/gir-1.0/Adw-1.gir"

let destination = URL(fileURLWithPath: outputDir).resolvingSymlinksInPath().standardizedFileURL.path
guard !destination.hasSuffix("Sources/Adwaita/Generated") else {
    print("ERROR: \(outputDir) holds hand-edited files. Generate into another directory.")
    exit(2)
}

// Parse GIR
let parser = GIRParser()
guard let namespace = parser.parse(url: URL(fileURLWithPath: girPath)) else {
    print("ERROR: Failed to parse \(girPath)")
    exit(1)
}

print("Parsed namespace: \(namespace.name) \(namespace.version)")
print("  Classes: \(namespace.classes.count)")
print("  Enumerations: \(namespace.enumerations.count)")
print("  Bitfields: \(namespace.bitfields.count)")

// Count non-deprecated
let active = namespace.classes.filter { !$0.isDeprecated && !deprecatedClasses.contains($0.name) && !handWrittenClasses.contains($0.name) }
print("  Active classes to generate: \(active.count)")

// Generate
let generator = SwiftGenerator(namespace: namespace, outputDir: outputDir)
do {
    try generator.generate()
    print("Code generation complete.")
} catch {
    print("ERROR: \(error)")
    exit(1)
}
