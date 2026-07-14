#!/usr/bin/env swift
import ApplicationServices
import AppKit

// Extracts the REAL on-screen position of every real desktop icon via the Accessibility
// API (hit-testing into Finder's desktop icon scroll area), and saves them to a JSON file
// keyed by filename. This bypasses AppleScript's `position of` property, which returns
// stale/meaningless values whenever "Keep arranged by" is active on the desktop.
// Usage: swift extract_positions.swift [output_file]
//
// Requires Accessibility permission for the process running this (System Settings >
// Privacy & Security > Accessibility).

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

guard AXIsProcessTrusted() else {
    print("Accessibility permission not granted to this process. Grant it in System Settings > Privacy & Security > Accessibility, then re-run.")
    exit(1)
}

guard let screen = NSScreen.main else {
    print("No main screen"); exit(1)
}
let screenHeight = screen.frame.height

// Hit-test a point known to land on a real desktop icon to discover Finder's desktop
// icon scroll area, then read all of its children directly instead of hit-testing each
// icon individually. Any on-desktop-icon point works here; this one is a safe guess
// (top of the rightmost icon column) and self-corrects since we search from the hit
// element upward for the first AXScrollArea ancestor.
let systemWide = AXUIElementCreateSystemWide()
var probeElement: AXUIElement?
let probePoint = CGPoint(x: screen.frame.maxX - 40, y: 60)
guard AXUIElementCopyElementAtPosition(systemWide, Float(probePoint.x), Float(probePoint.y), &probeElement) == .success,
      let probe = probeElement
else {
    print("Hit test failed at \(probePoint) -- is there a desktop icon near the top-right corner?")
    exit(1)
}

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
    print("Could not find the desktop icon scroll area. Is anything on the desktop right now?")
    exit(1)
}

struct IconPosition {
    let name: String
    let centerX: CGFloat
    let centerY: CGFloat // AppKit/SpriteKit bottom-left-origin
}

var results: [IconPosition] = []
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
        results.append(IconPosition(name: title, centerX: centerX, centerY: centerY))
    }
}

let outputPath = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : NSHomeDirectory() + "/Documents/BIGD'SPROJECTS/noidea2/IconPositions.json"

let jsonEntries = results.map { icon -> String in
    let escapedName = icon.name.replacingOccurrences(of: "\"", with: "\\\"")
    return "  \"\(escapedName)\": {\"x\": \(icon.centerX), \"y\": \(icon.centerY)}"
}
let json = "{\n" + jsonEntries.joined(separator: ",\n") + "\n}\n"
try? json.write(toFile: outputPath, atomically: true, encoding: .utf8)

print("Found \(results.count) real desktop icon position(s), wrote to \(outputPath)")
for icon in results {
    print("  \(icon.name): (\(icon.centerX), \(icon.centerY))")
}
