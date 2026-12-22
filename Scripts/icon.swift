// SPDX-License-Identifier: AGPL-3.0-only
import AppKit

let im = NSImage(size: NSSize(width: 1024, height: 1024))
im.lockFocus()
let shape = NSBezierPath(
  roundedRect: NSRect(x: 60, y: 60, width: 904, height: 904), xRadius: 208, yRadius: 208)
NSGradient(
  starting: NSColor(calibratedRed: 0.04, green: 0.25, blue: 0.54, alpha: 1),
  ending: NSColor(calibratedRed: 0, green: 0.8, blue: 0.72, alpha: 1))!.draw(in: shape, angle: 60)
NSColor.white.setStroke()
let line = NSBezierPath()
line.lineWidth = 64
line.lineCapStyle = .round
line.lineJoinStyle = .round
line.move(to: NSPoint(x: 512, y: 772))
line.line(to: NSPoint(x: 512, y: 382))
line.move(to: NSPoint(x: 339, y: 550))
line.line(to: NSPoint(x: 512, y: 377))
line.line(to: NSPoint(x: 685, y: 550))
line.move(to: NSPoint(x: 269, y: 332))
line.line(to: NSPoint(x: 269, y: 250))
line.line(to: NSPoint(x: 755, y: 250))
line.line(to: NSPoint(x: 755, y: 332))
line.stroke()
im.unlockFocus()
try NSBitmapImageRep(data: im.tiffRepresentation!)!.representation(using: .png, properties: [:])!
  .write(to: URL(fileURLWithPath: "logo.png"))
