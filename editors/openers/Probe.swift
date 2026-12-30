import AppKit
import UniformTypeIdentifiers

// Query sample URLs because a type's default viewer can differ from Finder's
// application for the exact filename. Nothing is opened or registered here.
func inspect() throws {
  let editor = CommandLine.arguments[1]
  if NSWorkspace.shared.urlForApplication(withBundleIdentifier: editor) == nil {
    fputs("editor bundle is not registered\n", stderr)
    exit(2)
  }
  let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(
    at: directory, withIntermediateDirectories: false,
    attributes: [.posixPermissions: 0o700])
  defer { try? FileManager.default.removeItem(at: directory) }
  for ext in CommandLine.arguments.dropFirst(2) {
    let sample = directory.appendingPathComponent("example." + ext)
    try Data("example\n".utf8).write(to: sample, options: .withoutOverwriting)
    let info = try sample.resourceValues(forKeys: [.contentTypeKey])
    guard let type = info.contentType else {
      print("\(ext)\tunknown\tno\t")
      continue
    }
    let current =
      NSWorkspace.shared.urlForApplication(toOpen: sample)
      .flatMap { Bundle(url: $0)?.bundleIdentifier } ?? ""
    // Dynamic identifiers can describe a single concrete suffix. Never claim
    // a broad data class, a directory, an executable or a shared video type.
    let narrow = type.isDynamic && type.preferredFilenameExtension?.lowercased() == ext
    let text =
      type.conforms(to: .text) || type.conforms(to: .json) || type.identifier == "public.svg-image"
    // JavaScript is an executable *type* on some Macs even for a document
    // without an executable bit. Handle only this named source declaration.
    let script =
      ["js", "mjs", "cjs"].contains(ext) && type.identifier == "com.netscape.javascript-source"
    // Some Macs give .ts a transport type of its own. A second extension in
    // this registration (e.g. a video format) disqualifies the override.
    let onlyTS =
      ext == "ts" && type.identifier == "public.mpeg-2-transport-stream"
      && type.tags[.filenameExtension]?.map { $0.lowercased() } == ["ts"]
    let safe =
      onlyTS
      || (((text || narrow) && !type.conforms(to: .executable) || script)
        && !type.conforms(to: .directory)
        && !type.conforms(to: .audiovisualContent)
        && !["public.text", "public.content", "public.data", "public.item"].contains(
          type.identifier)
        && (ext != "ts" || narrow || type.identifier.lowercased().contains("typescript")))
    print("\(ext)\t\(type.identifier)\t\(safe ? "yes" : "no")\t\(current)")
  }
}
do { try inspect() } catch {
  fputs("Unable to inspect sample documents: \(error.localizedDescription)\n", stderr)
  exit(2)
}
