import AppKit
import Foundation

/// Legacy entry point. Prefer `logo/AppIcon.png` via `Scripts/build-app.sh`.
/// Copies the brand icon when present so older docs that invoke this script still work.

let candidates = [
    "logo/AppIcon.png",
    "logo/icon.png",
    "docs/icon.png",
]
guard let sourcePath = candidates.first(where: { FileManager.default.fileExists(atPath: $0) }),
      let image = NSImage(contentsOfFile: sourcePath),
      let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:])
else {
    fputs("Missing logo/AppIcon.png — place the NotchPanel logo under logo/\n", stderr)
    exit(1)
}

let destination = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"
do {
    try png.write(to: URL(fileURLWithPath: destination))
} catch {
    fputs("\(error)\n", stderr)
    exit(1)
}
