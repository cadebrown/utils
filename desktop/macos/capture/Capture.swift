import AppKit
import Darwin
import Foundation

struct CaptureError: Error, CustomStringConvertible {
  let description: String
  init(_ message: String) { description = message }
}

// Resolve every directory component with O_NOFOLLOW; retain the directory descriptor
// throughout the operation so renames cannot redirect the final write.
func openDirectory(_ path: String) throws -> Int32 {
  guard path.hasPrefix("/"), !path.split(separator: "/").contains("..") else {
    throw CaptureError("destination must be an absolute path without ..")
  }
  var fd = open("/", O_RDONLY | O_DIRECTORY | O_CLOEXEC)
  guard fd >= 0 else { throw CaptureError("cannot open filesystem root") }
  for component in path.split(separator: "/") where component != "." {
    let next = openat(fd, String(component), O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
    close(fd)
    guard next >= 0 else {
      throw CaptureError("cannot open destination directory without following symlinks: \(path)")
    }
    fd = next
  }
  return fd
}

protocol PasteboardWriter { func copy(_ data: Data, type: String) throws }
struct SystemPasteboard: PasteboardWriter {
  func copy(_ data: Data, type: String) throws {
    let item = NSPasteboardItem()
    guard item.setData(data, forType: NSPasteboard.PasteboardType(type)) else {
      throw CaptureError("could not prepare clipboard item")
    }
    let board = NSPasteboard.general
    board.clearContents()
    guard board.writeObjects([item]) else { throw CaptureError("could not write clipboard") }
  }
}

// A capture is first held in memory; publication uses O_EXCL and never opens an
// existing name. The caller supplies only the newly produced capture bytes.
func publish(
  _ data: Data, directory: String, kind: String, ext: String, timestamp: String,
  pasteboard: PasteboardWriter
) throws -> String {
  guard !data.isEmpty else { throw CaptureError("capture is empty") }
  let fd = try openDirectory(directory)
  defer { close(fd) }
  let base = "\(kind)_\(timestamp)"
  for index in 0..<10000 {
    let name = "\(base)\(index == 0 ? "" : "_\(index)").\(ext)"
    let output = openat(fd, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
    if output < 0 {
      if errno == EEXIST { continue }
      throw CaptureError("cannot create capture: \(String(cString: strerror(errno)))")
    }
    var writeError: Int32 = 0
    data.withUnsafeBytes { raw in
      var offset = 0
      while offset < raw.count {
        let n = Darwin.write(output, raw.baseAddress!.advanced(by: offset), raw.count - offset)
        if n < 0 {
          if errno == EINTR { continue }
          writeError = errno
          break
        }
        if n == 0 {
          writeError = EIO
          break
        }
        offset += n
      }
    }
    if close(output) != 0 && writeError == 0 { writeError = errno }
    if writeError != 0 {
      throw CaptureError(
        "write failed; incomplete file \(name) may remain: \(String(cString: strerror(writeError)))"
      )
    }
    if kind == "shot" {
      let types = ["png": "public.png", "jpg": "public.jpeg", "tiff": "public.tiff"]
      guard let type = types[ext] else { throw CaptureError("unsupported image format") }
      do { try pasteboard.copy(data, type: type) } catch {
        throw CaptureError("saved \(name), but clipboard copy failed: \(error)")
      }
    }
    return name
  }
  throw CaptureError("too many captures with the same timestamp")
}

func resultExists(status: Int32, path: String) throws -> Bool {
  guard status == 0 else { throw CaptureError("screencapture failed with status \(status)") }
  return FileManager.default.fileExists(atPath: path)
}

func timestamp(_ date: Date = Date()) -> String {
  let formatter = DateFormatter()
  formatter.locale = Locale(identifier: "en_US_POSIX")
  formatter.dateFormat = "yyyyMMdd_HHmmss"
  return formatter.string(from: date)
}

#if !TESTING
  func run() throws {
    let args = Array(CommandLine.arguments.dropFirst())
    if args.contains("--help") {
      print(
        "Usage: workstation-capture --directory ABSOLUTE_PATH [--format png|jpg|tiff] display|selection|record"
      )
      print(
        "selection: drag to select, Space for a window, Escape to cancel. Stop a recording from the menu bar."
      )
      return
    }
    guard args.count == 3 || args.count == 5, args[0] == "--directory" else {
      throw CaptureError("use --help for usage")
    }
    let directory = (args[1] as NSString).expandingTildeInPath
    var format = "png"
    let action: String
    if args.count == 5 {
      guard args[2] == "--format", ["png", "jpg", "tiff"].contains(args[3]) else {
        throw CaptureError("format must be png, jpg or tiff")
      }
      format = args[3]
      action = args[4]
    } else {
      action = args[2]
    }
    guard ["display", "selection", "record"].contains(action) else {
      throw CaptureError("unknown capture action")
    }
    // Fail before asking for screen access if the destination is unusable.
    let dirfd = try openDirectory(directory)
    close(dirfd)
    let scratch = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(
      "workstation-capture-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(
      at: scratch, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    var completed = false
    defer { if completed { try? FileManager.default.removeItem(at: scratch) } }
    let ext = action == "record" ? "mov" : format
    let result = scratch.appendingPathComponent("capture.\(ext)")
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    switch action {
    case "display": process.arguments = ["-m", "-t", format, result.path]
    case "selection": process.arguments = ["-i", "-t", format, result.path]
    default: process.arguments = ["-i", "-v", "-J", "video", result.path]
    }
    do {
      try process.run()
      process.waitUntilExit()
      // Escape in interactive capture leaves no file. Do not inspect old captures.
      guard try resultExists(status: process.terminationStatus, path: result.path) else {
        completed = true
        return
      }
      let data = try Data(contentsOf: result, options: .mappedIfSafe)
      let name = try publish(
        data, directory: directory, kind: action == "record" ? "rec" : "shot", ext: ext,
        timestamp: timestamp(), pasteboard: SystemPasteboard())
      completed = true
      print("Saved \(name)\(action == "record" ? "" : " and copied it to the clipboard")")
    } catch {
      throw CaptureError("\(error); temporary capture, if present, is at \(result.path)")
    }
  }
  @main struct Main {
    static func main() {
      do { try run() } catch {
        fputs("workstation-capture: \(error)\n", stderr)
        exit(1)
      }
    }
  }
#endif
