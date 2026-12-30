import Foundation

@main
struct FileTest {
  static func main() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: dir) }
    let extensions: Set<String> = ["lean", "mlir"]
    let file = dir.appendingPathComponent("sample.lean")
    func check(_ url: URL, _ wanted: Bool) throws {
      let result = try SourceFile.accepts(url, extensions: extensions)
      precondition(result == wanted)
    }
    try Data("theorem example1 : 1 = 1 := rfl".utf8).write(to: file)
    try check(file, true)
    try check(dir, false)
    let link = dir.appendingPathComponent("link.mlir")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
    try check(link, false)
    try Data([0, 1, 2, 255]).write(to: file)
    try check(file, false)
    try Data("example".utf8).write(to: file)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    try check(file, false)
    try check(dir.appendingPathComponent("Sample.xcodeproj"), false)
    try check(dir.appendingPathComponent("video.ts"), false)
  }
}
