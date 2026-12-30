import AppKit
import Darwin
import Foundation

// Opening a document never runs a user-supplied command. Reject directories,
// devices, links, executables and binary content even when the suffix matches.
enum SourceFile {
  static func accepts(_ url: URL, extensions: Set<String>) throws -> Bool {
    guard url.isFileURL, extensions.contains(url.pathExtension.lowercased()) else { return false }
    let descriptor = open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
    guard descriptor >= 0 else { return false }
    let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    defer { try? file.close() }
    var info = stat()
    guard fstat(descriptor, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
      info.st_mode & 0o111 == 0
    else { return false }
    let prefix = try file.read(upToCount: 65536) ?? Data()
    guard !prefix.contains(0) else { return false }
    // A multibyte scalar may straddle the end of a full read.
    let maxDrop = prefix.count == 65536 ? 3 : 0
    return (0...maxDrop).contains { String(data: prefix.dropLast($0), encoding: .utf8) != nil }
  }
}

#if !TESTING
  @main
  final class SourceApp: NSObject, NSApplicationDelegate {
    static func main() {
      let app = NSApplication.shared
      let delegate = SourceApp()
      app.delegate = delegate
      withExtendedLifetime(delegate) { app.run() }
    }
    private var opening = false
    func applicationDidFinishLaunching(_ notification: Notification) {
      if !opening { NSApp.terminate(nil) }
    }
    func application(_ application: NSApplication, open urls: [URL]) {
      opening = true
      let workspace = NSWorkspace.shared
      let formats = Set(
        Bundle.main.object(forInfoDictionaryKey: "SourceExtensions") as? [String] ?? [])
      guard let editor = workspace.urlForApplication(withBundleIdentifier: "com.microsoft.VSCode"),
        !urls.isEmpty,
        urls.allSatisfy({ (try? SourceFile.accepts($0, extensions: formats)) == true })
      else {
        let warning = NSAlert()
        warning.messageText = "Choose an application with Open With"
        warning.informativeText =
          "This helper only sends supported local text files to Visual Studio Code."
        warning.runModal()
        application.terminate(nil)
        return
      }
      workspace.open(urls, withApplicationAt: editor, configuration: .init()) { _, error in
        DispatchQueue.main.async {
          if let error { NSApp.presentError(error) }
          NSApp.terminate(nil)
        }
      }
    }
  }
#endif
