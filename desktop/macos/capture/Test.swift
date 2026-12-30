import Darwin
import Foundation

final class MockPasteboard: PasteboardWriter {
  var entries: [(Data, String)] = []
  func copy(_ data: Data, type: String) throws { entries.append((data, type)) }
}

@main struct Tests {
  static func main() throws {
    let root = URL(fileURLWithPath: String(cString: realpath(NSTemporaryDirectory(), nil)!))
      .appendingPathComponent("capture-test-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: root) }
    let folder = root.appendingPathComponent("with spaces")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    let cancelled = try resultExists(status: 0, path: root.appendingPathComponent("cancelled").path)
    precondition(!cancelled)
    do {
      _ = try resultExists(status: 1, path: "unused")
      fatalError("failed capture accepted")
    } catch {}
    let board = MockPasteboard()
    let bytes = Data([1, 2, 3])
    let time = "20260102_030405"
    let existing = folder.appendingPathComponent("shot_\(time).png")
    try Data([99]).write(to: existing)
    let name = try publish(
      bytes, directory: folder.path, kind: "shot", ext: "png", timestamp: time, pasteboard: board)
    precondition(name == "shot_\(time)_1.png")
    let existingData = try Data(contentsOf: existing)
    precondition(existingData == Data([99]))
    let writtenData = try Data(contentsOf: folder.appendingPathComponent(name))
    precondition(writtenData == bytes)
    precondition(
      board.entries.count == 1 && board.entries[0].0 == bytes && board.entries[0].1 == "public.png")
    let jpeg = try publish(
      bytes, directory: folder.path, kind: "shot", ext: "jpg", timestamp: time, pasteboard: board)
    precondition(jpeg == "shot_\(time).jpg" && board.entries.last!.1 == "public.jpeg")
    let movie = try publish(
      bytes, directory: folder.path, kind: "rec", ext: "mov", timestamp: time, pasteboard: board)
    precondition(movie == "rec_\(time).mov" && board.entries.count == 2)
    let link = root.appendingPathComponent("link")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder)
    do {
      _ = try publish(
        bytes, directory: link.path, kind: "shot", ext: "png", timestamp: time, pasteboard: board)
      fatalError("symlink accepted")
    } catch {}
    do {
      _ = try publish(
        Data(), directory: folder.path, kind: "shot", ext: "png", timestamp: time, pasteboard: board
      )
      fatalError("empty capture accepted")
    } catch {}
    print("capture fixture checks passed")
  }
}
