import AppKit
import QuickLookThumbnailing
import ApplicationServices

struct DesktopIconInfo {
    let name: String
    let url: URL
    let icon: NSImage
    let position: CGPoint // AppKit bottom-left-origin coordinates on the target screen
}

enum FinderIconReader {
    static func scanDesktop(screen: NSScreen) -> [DesktopIconInfo] {
        let fm = FileManager.default
        guard let desktopURL = fm.urls(for: .desktopDirectory, in: .userDomainMask).first,
              let desktopItems = try? fm.contentsOfDirectory(at: desktopURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        else { return [] }

        // Mounted disks/DMGs (e.g. installers like "ProtonVPN") show up as real desktop
        // icons in Finder but aren't files inside ~/Desktop -- they only exist under
        // /Volumes. Include every mounted volume except the boot volume itself.
        let mountedVolumes = fm.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeIsRootFileSystemKey], options: [.skipHiddenVolumes]) ?? []
        let volumeItems = mountedVolumes.filter { url in
            let isRoot = (try? url.resourceValues(forKeys: [.volumeIsRootFileSystemKey]))?.volumeIsRootFileSystem ?? false
            return !isRoot
        }

        let sortedItems = (desktopItems + volumeItems).sorted {
            $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
        }

        let realPositions = realIconPositions(screen: screen)
        print("[DesktopGravity] real AX positions found for \(realPositions.count) icon(s)")

        let visible = screen.visibleFrame
        let frame = screen.frame
        let margin: CGFloat = 40
        let spacing: CGFloat = 100
        let topY = visible.maxY - frame.minY - margin
        let rightX = visible.maxX - frame.minX - margin
        let bottomY = visible.minY - frame.minY + margin
        let rowsPerColumn = max(Int((topY - bottomY) / spacing) + 1, 1)

        var results: [DesktopIconInfo] = []
        var fallbackIndex = 0
        for url in sortedItems {
            let name = url.lastPathComponent
            let icon = thumbnail(for: url, pixelSize: 128)

            let position: CGPoint
            if let real = realPositions[name] {
                position = real
            } else {
                let column = fallbackIndex / rowsPerColumn
                let row = fallbackIndex % rowsPerColumn
                position = CGPoint(x: rightX - CGFloat(column) * spacing, y: topY - CGFloat(row) * spacing)
                fallbackIndex += 1
            }

            results.append(DesktopIconInfo(name: name, url: url, icon: icon, position: position))
        }
        return results
    }

    /// Reads each real desktop icon's true on-screen position via the Accessibility API
    /// (hit-testing into Finder's desktop icon scroll area), keyed by filename, in
    /// AppKit/SpriteKit bottom-left-origin coordinates. This is the ground truth --
    /// unlike AppleScript's `position of` property, it reflects whatever Finder is
    /// actually rendering right now regardless of "Keep arranged by" mode. Falls back to
    /// an empty result (letting the caller use its own grid) if Accessibility isn't
    /// granted to this app or no icon could be found to seed the hit-test.
    private static func realIconPositions(screen: NSScreen) -> [String: CGPoint] {
        guard AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) else {
            print("[DesktopGravity] Accessibility permission not granted -- using computed grid layout instead of real positions")
            return [:]
        }

        func axAttr<T>(_ element: AXUIElement, _ attribute: String) -> T? {
            var value: AnyObject?
            guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
            return value as? T
        }
        func axPoint(_ element: AXUIElement, _ attribute: String) -> CGPoint? {
            var value: AnyObject?
            guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success, let v = value else { return nil }
            var point = CGPoint.zero
            AXValueGetValue(v as! AXValue, .cgPoint, &point)
            return point
        }
        func axSize(_ element: AXUIElement, _ attribute: String) -> CGSize? {
            var value: AnyObject?
            guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success, let v = value else { return nil }
            var size = CGSize.zero
            AXValueGetValue(v as! AXValue, .cgSize, &size)
            return size
        }

        // Hit-test a point that should land on a real desktop icon to discover Finder's
        // desktop icon scroll area, then read all its children directly. The top-right
        // corner (where a fresh/auto-arranged item normally lands) is a reasonable guess;
        // if nothing is there this simply yields no real positions and we fall back.
        let systemWide = AXUIElementCreateSystemWide()
        var probeElement: AXUIElement?
        let probePoint = CGPoint(x: screen.frame.maxX - 40, y: 60)
        guard AXUIElementCopyElementAtPosition(systemWide, Float(probePoint.x), Float(probePoint.y), &probeElement) == .success,
              let probe = probeElement
        else { return [:] }

        var current: AXUIElement = probe
        var scrollArea: AXUIElement?
        for _ in 0..<6 {
            var parentValue: AnyObject?
            guard AXUIElementCopyAttributeValue(current, kAXParentAttribute as CFString, &parentValue) == .success,
                  let parent = parentValue
            else { break }
            let parentEl = parent as! AXUIElement
            if (axAttr(parentEl, kAXRoleAttribute as String) as String?) == "AXScrollArea" {
                scrollArea = parentEl
                break
            }
            current = parentEl
        }

        guard let scrollArea = scrollArea, let groups: [AXUIElement] = axAttr(scrollArea, kAXChildrenAttribute as String) else {
            return [:]
        }

        let screenHeight = screen.frame.height
        var positions: [String: CGPoint] = [:]
        for group in groups {
            guard let images: [AXUIElement] = axAttr(group, kAXChildrenAttribute as String) else { continue }
            for img in images {
                guard let title: String = axAttr(img, kAXTitleAttribute as String),
                      let pos = axPoint(img, kAXPositionAttribute as String),
                      let size = axSize(img, kAXSizeAttribute as String)
                else { continue }
                // AX position is the icon's top-left corner in CG top-left-origin global
                // coordinates; convert to a center point in AppKit's bottom-left-origin space.
                let centerX = pos.x + size.width / 2
                let centerY = screenHeight - (pos.y + size.height / 2)
                positions[title] = CGPoint(x: centerX, y: centerY)
            }
        }
        return positions
    }

    /// NSWorkspace.icon(forFile:) only returns a generic file-type icon, not the real
    /// Finder-style content preview. QLThumbnailGenerator is the actual API Finder/Quick
    /// Look use to render real thumbnails, so we call it synchronously per item (this scan
    /// only runs once per Drop Desktop click, so blocking briefly here is acceptable).
    private static func thumbnail(for url: URL, pixelSize: CGFloat) -> NSImage {
        let semaphore = DispatchSemaphore(value: 0)
        var resultImage: NSImage?
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: CGSize(width: pixelSize, height: pixelSize),
            scale: 2.0,
            representationTypes: .all
        )
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { thumbnail, error in
            resultImage = thumbnail?.nsImage
            if let error = error {
                print("[DesktopGravity] QuickLook thumbnail failed for '\(url.lastPathComponent)': \(error)")
            }
            semaphore.signal()
        }
        semaphore.wait()
        return resultImage ?? NSWorkspace.shared.icon(forFile: url.path)
    }
}
