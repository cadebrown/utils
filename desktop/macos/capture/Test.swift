import AppKit
import Darwin
import Foundation

final class MockPasteboard: PasteboardWriter {
  var items: [NSPasteboardItem] = []
  var writes = 0
  var changeCount = 7
  var fail = false
  func write(_ proposed: [NSPasteboardItem]) throws {
    guard !fail else { throw CaptureError("injected write failure") }
    items = proposed
    writes += 1
    changeCount += 1
  }
}

func bitmap(_ byte: UInt8, _ type: ImageFormat = .png) -> Data {
  let image = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 1, bitsPerSample: 8,
    samplesPerPixel: 3, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB,
    bytesPerRow: 6, bitsPerPixel: 24)!
  for i in 0..<6 { image.bitmapData![i] = byte }
  return image.representation(using: type.encoding, properties: [:])!
}

func expectError(_ status: Int32 = 1, _ block: () throws -> Void) throws {
  do {
    try block()
    fatalError("unexpected success")
  } catch let failure as CaptureError {
    precondition(failure.status == status, failure.description)
  }
}

@main struct Tests {
  static func main() throws {
    let fm = FileManager.default
    guard let temp = realpath(NSTemporaryDirectory(), nil) else { fatalError() }
    defer { free(temp) }
    let root = URL(fileURLWithPath: String(cString: temp))
      .appendingPathComponent("capture-test-\(UUID().uuidString)")
    try fm.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: root) }
    let folder = root.appendingPathComponent("with spaces")
    try fm.createDirectory(at: folder, withIntermediateDirectories: false)
    let board = MockPasteboard()
    let white = bitmap(255)
    let blue = bitmap(80)
    let time = "20260102_030405"
    let existing = folder.appendingPathComponent("shot_\(time).png")
    try Data([99]).write(to: existing)
    let base = ["--directory", folder.path]
    func run(_ options: [String], _ launch: ([String]) throws -> Int32) throws -> [String] {
      try capture(
        CapturePlan(base + options), displays: 2, board: board,
        time: { time }, launch: launch)
    }
    func file(_ name: String) throws -> Data {
      try Data(contentsOf: folder.appendingPathComponent(name))
    }
    func output(_ args: [String]) -> URL { URL(fileURLWithPath: args.last!) }

    let names = try run(["display"]) { args in
      precondition(args.dropLast() == ["-m", "-t", "png"])
      try white.write(to: output(args))
      return 0
    }
    precondition(names == ["shot_\(time)_1.png"])
    let old = try Data(contentsOf: existing)
    let saved = try file(names[0])
    precondition(old == Data([99]) && saved == white)
    let attrs = try fm.attributesOfItem(atPath: folder.appendingPathComponent(names[0]).path)
    precondition((attrs[.posixPermissions] as! NSNumber).intValue == 0o600)
    precondition(board.writes == 1 && board.items.count == 1)
    precondition(board.items[0].data(forType: .png) == white)
    precondition(NSBitmapImageRep(data: board.items[0].data(forType: .tiff)!)?.pixelsWide == 2)

    let both = try run(["--all-displays", "display"]) { args in
      precondition(args.dropLast(2) == ["-t", "png"])
      // Complete in reverse order. Argument order must still win.
      try blue.write(to: output(args))
      try white.write(to: URL(fileURLWithPath: args[2]))
      return 0
    }
    precondition(both == ["shot_\(time)_2.png", "shot_\(time)_3.png"])
    precondition(board.writes == 2 && board.items.count == 2)
    let captured = try both.map(file)
    precondition(captured == [white, blue])
    precondition(board.items.map { $0.data(forType: .png) } == captured)

    #if PRIVATE_PASTEBOARD
      // Exercise the system pasteboard service only under a unique non-general name.
      let privateBoard = NSPasteboard.withUniqueName()
      defer { privateBoard.releaseGlobally() }
      let sink = ImagePasteboard(board: privateBoard)
      try sink.write(board.items)
      precondition(privateBoard.pasteboardItems?.map { $0.data(forType: .png) } == captured)
    #endif

    for ext in [ImageFormat.jpg, .tiff] {
      let original = bitmap(127, ext)
      let image = try run(["--format", ext.rawValue, "selection"]) { args in
        precondition(args.dropLast() == ["-i", "-t", ext.rawValue])
        try original.write(to: output(args))
        return 0
      }
      let bytes = try file(image[0])
      precondition(bytes == original && image[0].hasSuffix("." + ext.rawValue))
      precondition(board.items.count == 1 && board.items[0].data(forType: ext.type) == original)
      for type in [NSPasteboard.PasteboardType.png, .tiff] {
        precondition(NSBitmapImageRep(data: board.items[0].data(forType: type)!) != nil)
      }
    }
    let movieData = Data([0, 0, 0, 16]) + Data("ftypqt  ".utf8) + Data(count: 4)
    let beforeMovie = board.writes
    let movie = try run(["record"]) { args in
      precondition(args.dropLast() == ["-i", "-v", "-U", "-J", "video"])
      try movieData.write(to: output(args))
      return 0
    }
    let movieBytes = try file(movie[0])
    precondition(
      movie == ["rec_\(time).mov"] && movieData == movieBytes && board.writes == beforeMovie)
    let switched = try run(["record"]) { args in
      try blue.write(to: output(args))
      return 0
    }
    precondition(switched == ["shot_\(time)_4.png"] && board.writes == beforeMovie + 1)
    precondition(board.items[0].data(forType: .png) == blue)
    let beforeFailures = board.writes
    for action in ["record", "selection"] {
      let cancelled = try run([action]) { _ in 0 }
      precondition(cancelled.isEmpty)
    }
    try expectError { _ = try run(["display"]) { _ in 1 } }
    try expectError { _ = try run(["display"]) { _ in 0 } }
    try expectError { _ = try CapturePlan(base + ["--all-displays", "selection"]) }
    try expectError { _ = try CapturePlan(base + ["--format", "raw", "display"]) }
    try expectError { _ = try Still(Data([1, 2, 3]), format: .png) }
    try expectError {
      _ = try capture(CapturePlan(base + ["--all-displays", "display"]), displays: 0, board: board)
      {
        _ in fatalError("zero displays launched")
      }
    }
    var recovery: URL?
    try expectError {
      _ = try run(["--all-displays", "display"]) { args in
        let first = URL(fileURLWithPath: args[2])
        recovery = first
        try white.write(to: first)
        return 0
      }
    }
    // A display disappeared. Leave the first image recoverable without
    // copying an incomplete result or mistaking it for a future screenshot.
    let retained = try Data(contentsOf: recovery!)
    precondition(retained == white && board.writes == beforeFailures)
    try fm.removeItem(at: recovery!.deletingLastPathComponent())

    let link = root.appendingPathComponent("link")
    try fm.createSymbolicLink(at: link, withDestinationURL: folder)
    try expectError(4) {
      _ = try capture(
        CapturePlan(["--directory", link.path, "display"]), displays: 1, board: board
      ) {
        _ in fatalError("symlink accepted")
      }
    }
    try expectError(2) {
      _ = try run(["selection"]) { args in
        try white.write(to: output(args))
        board.changeCount += 1
        return 0
      }
    }
    let afterRace = try file("shot_\(time)_5.png")
    precondition(afterRace == white)
    board.fail = true
    try expectError(3) {
      _ = try run(["display"]) { args in
        try blue.write(to: output(args))
        return 0
      }
    }
    let afterError = try file("shot_\(time)_6.png")
    precondition(afterError == blue)
    precondition(board.writes == beforeFailures)
    print("Capture fixtures passed")
  }
}
