#!/usr/bin/env swift
import AppKit
import QuickLookThumbnailing

// Extracts a real Finder-style thumbnail (not a generic type icon) for every item on the
// real Desktop, so results can be inspected directly instead of trusting a live overlay.
// Usage: swift extract_icons.swift [output_dir]

let outputDir = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : NSHomeDirectory() + "/Documents/BIGD'SPROJECTS/noidea2/IconExport"

let fm = FileManager.default
try? fm.createDirectory(atPath: outputDir, withIntermediateDirectories: true)

guard let desktopURL = fm.urls(for: .desktopDirectory, in: .userDomainMask).first,
      let desktopItems = try? fm.contentsOfDirectory(at: desktopURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
else {
    print("Could not read Desktop directory")
    exit(1)
}

// Mounted disks/DMGs (installers like "ProtonVPN", "WindscribeInstaller") show up as real
// desktop icons in Finder but aren't files inside ~/Desktop -- they only appear under
// /Volumes. Include every mounted volume except the boot volume itself.
let mountedVolumes = fm.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeIsRootFileSystemKey], options: [.skipHiddenVolumes]) ?? []
let volumeItems = mountedVolumes.filter { url in
    let isRoot = (try? url.resourceValues(forKeys: [.volumeIsRootFileSystemKey]))?.volumeIsRootFileSystem ?? false
    return !isRoot
}

let items = desktopItems + volumeItems
print("Found \(desktopItems.count) Desktop file(s) + \(volumeItems.count) mounted volume(s): \(volumeItems.map { $0.lastPathComponent })")

let generator = QLThumbnailGenerator.shared

func generateThumbnail(for url: URL, pixelSize: CGFloat) -> NSImage? {
    let semaphore = DispatchSemaphore(value: 0)
    var resultImage: NSImage?
    let request = QLThumbnailGenerator.Request(
        fileAt: url,
        size: CGSize(width: pixelSize, height: pixelSize),
        scale: 2.0,
        representationTypes: .all
    )
    generator.generateBestRepresentation(for: request) { thumbnail, error in
        if let thumbnail = thumbnail {
            resultImage = thumbnail.nsImage
        } else if let error = error {
            print("QuickLook error for \(url.lastPathComponent): \(error)")
        }
        semaphore.signal()
    }
    semaphore.wait()
    return resultImage ?? NSWorkspace.shared.icon(forFile: url.path)
}

var count = 0
for url in items {
    guard let image = generateThumbnail(for: url, pixelSize: 256) else {
        print("FAILED: \(url.lastPathComponent)")
        continue
    }
    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let pngData = rep.representation(using: .png, properties: [:])
    else {
        print("PNG conversion failed: \(url.lastPathComponent)")
        continue
    }
    let outputURL = URL(fileURLWithPath: outputDir).appendingPathComponent(url.lastPathComponent + ".png")
    try? pngData.write(to: outputURL)
    count += 1
    print("Exported: \(url.lastPathComponent)")
}
print("Done. Exported \(count)/\(items.count) icons to \(outputDir)")
