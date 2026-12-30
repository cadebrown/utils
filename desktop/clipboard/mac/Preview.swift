import AppKit
import Foundation

@main struct Preview {
  static func main() throws {
    _ = NSApplication.shared
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 96, pixelsHigh: 96, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    for y in 0..<96 {
      for x in 0..<96 {
        bitmap.setColor(
          NSColor(calibratedRed: CGFloat(x) / 96, green: CGFloat(y) / 96, blue: 0.65, alpha: 1),
          atX: x, y: y)
      }
    }
    let png = bitmap.representation(using: .png, properties: [:])!
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let examples = [
      Entry(
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, date: now,
        formats: [
          "public.utf8-plain-text": Data("A synthetic note for the design review".utf8),
          "public.html": Data("<b>Example</b>".utf8),
        ]),
      Entry(
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
        date: now.addingTimeInterval(-600), formats: ["public.png": png]),
      Entry(
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!,
        date: now.addingTimeInterval(-3600),
        formats: [
          "public.utf8-plain-text": Data("Second sample item".utf8),
          "public.rtf": Data("{\\rtf1 example}".utf8),
        ]),
    ]
    for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
      let controller = Controller(maxItems: 1000, hours: 72, excluded: [])
      controller.entries = examples
      controller.makePanel()
      let view = controller.panel.contentView!
      view.appearance = NSAppearance(named: appearance)
      controller.statusLabel.stringValue = "Recording"
      controller.table.selectRowIndexes(IndexSet([0, 1]), byExtendingSelection: false)
      view.layoutSubtreeIfNeeded()
      precondition(thumbnail(examples[1]) != nil)
      let rect = view.bounds
      guard let rep = view.bitmapImageRepForCachingDisplay(in: rect) else {
        fatalError("No bitmap context")
      }
      view.cacheDisplay(in: rect, to: rep)
      guard let data = rep.representation(using: .png, properties: [:]) else {
        fatalError("PNG encoding failed")
      }
      try data.write(
        to: URL(fileURLWithPath: CommandLine.arguments[1] + "/clipboard-preview-" + name + ".png"))
      controller.panel.close()
    }
  }
}
