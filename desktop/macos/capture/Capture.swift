import AppKit
import Darwin
import Foundation
import ImageIO

struct CaptureError: Error, CustomStringConvertible {
  let description: String
  let status: Int32
  init(_ message: String, status: Int32 = 1) {
    description = message
    self.status = status
  }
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

// A capture is first held in memory; publication uses O_EXCL and never opens an
// existing name. The caller supplies only the newly produced capture bytes.
func save(_ data: Data, directory: String, kind: String, ext: String, timestamp: String) throws
  -> String
{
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
    return name
  }
  throw CaptureError("too many captures with the same timestamp")
}

func timestamp(_ date: Date = Date()) -> String {
  let formatter = DateFormatter()
  formatter.locale = Locale(identifier: "en_US_POSIX")
  formatter.dateFormat = "yyyyMMdd_HHmmss"
  return formatter.string(from: date)
}

enum CaptureMode: String { case display, selection, record }
enum ImageFormat: String {
  case png, jpg, tiff
  var type: NSPasteboard.PasteboardType {
    switch self {
    case .png: return .png
    case .jpg: return .init("public.jpeg")
    case .tiff: return .tiff
    }
  }
  var encoding: NSBitmapImageRep.FileType {
    switch self {
    case .png: return .png
    case .jpg: return .jpeg
    case .tiff: return .tiff
    }
  }
}

struct CapturePlan {
  let mode: CaptureMode
  let directory: String
  let format: ImageFormat
  let allDisplays: Bool

  init(_ args: [String]) throws {
    guard args.count >= 3, args[0] == "--directory",
      let mode = CaptureMode(rawValue: args.last!)
    else { throw CaptureError("use --help for usage") }
    self.mode = mode
    directory = (args[1] as NSString).expandingTildeInPath
    var options = args.dropFirst(2).dropLast()
    var selected: ImageFormat?
    var all = false
    while let option = options.popFirst() {
      switch option {
      case "--all-displays" where mode == .display && !all: all = true
      case "--format" where selected == nil:
        guard let value = options.popFirst(), let type = ImageFormat(rawValue: value)
        else { throw CaptureError("format must be png, jpg or tiff") }
        selected = type
      default: throw CaptureError("unsupported capture option; use --help for usage")
      }
    }
    format = selected ?? .png
    allDisplays = all
  }

  func arguments(in scratch: URL, displays: Int) throws -> [String] {
    let count = allDisplays ? displays : 1
    guard (1...64).contains(count) else { throw CaptureError("invalid active display count") }
    let ext = mode == .record ? "mov" : format.rawValue
    let files = (0..<count).map {
      scratch.appendingPathComponent(String(format: "capture-%02d.", $0) + ext).path
    }
    switch mode {
    case .display: return (allDisplays ? [] : ["-m"]) + ["-t", format.rawValue] + files
    case .selection: return ["-i", "-t", format.rawValue] + files
    case .record: return ["-i", "-v", "-U", "-J", "video"] + files
    }
  }
}

// Prepare the complete, eager image representations before changing the pasteboard.
// The helper exits immediately after the write, so lazy providers cannot be used.
struct Still {
  let saved: Data
  let item: NSPasteboardItem
  init(_ data: Data, format: ImageFormat) throws {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      CGImageSourceGetStatus(source) == .statusComplete,
      let type = CGImageSourceGetType(source) as String?,
      let bitmap = NSBitmapImageRep(data: data)
    else { throw CaptureError("invalid image capture") }
    func representation(_ desired: ImageFormat) throws -> Data {
      if type == desired.type.rawValue { return data }
      guard let result = bitmap.representation(using: desired.encoding, properties: [:]),
        !result.isEmpty
      else { throw CaptureError("cannot encode screenshot") }
      return result
    }
    saved = try representation(format)
    item = NSPasteboardItem()
    for kind in format == .jpg ? [ImageFormat.png, .tiff, .jpg] : [.png, .tiff] {
      let bytes = kind == format ? saved : try representation(kind)
      guard item.setData(bytes, forType: kind.type)
      else { throw CaptureError("cannot prepare clipboard image") }
    }
  }
}

protocol PasteboardWriter {
  var changeCount: Int { get }
  func write(_ items: [NSPasteboardItem]) throws
}
struct ImagePasteboard: PasteboardWriter {
  let board: NSPasteboard
  var changeCount: Int { board.changeCount }
  func write(_ items: [NSPasteboardItem]) throws {
    let count = board.prepareForNewContents(with: [.currentHostOnly])
    guard board.changeCount == count, board.writeObjects(items) else {
      throw CaptureError("could not write images")
    }
  }
}

func isQuickTime(_ data: Data) -> Bool {
  guard data.count >= 12 else { return false }
  let atom = String(decoding: data[4..<8], as: UTF8.self)
  if ["wide", "moov", "mdat"].contains(atom) { return true }
  let brand = String(decoding: data[8..<12], as: UTF8.self)
  return atom == "ftyp" && ["qt  ", "mp41", "mp42", "isom", "avc1"].contains(brand)
}

// Never infer the result from the shortcut or the supplied extension. The
// interactive video toolbar can switch to a still before the user confirms.
func capture(
  _ plan: CapturePlan, displays: Int, board: PasteboardWriter, time: () -> String = { timestamp() },
  launch: ([String]) throws -> Int32
) throws -> [String] {
  do { close(try openDirectory(plan.directory)) } catch {
    throw CaptureError("check the capture directory: \(error)", status: 4)
  }
  let manager = FileManager.default
  let scratch = manager.temporaryDirectory.appendingPathComponent(
    "workstation-capture-\(UUID().uuidString)", isDirectory: true)
  try manager.createDirectory(
    at: scratch, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
  var keep = false
  defer { if !keep { try? manager.removeItem(at: scratch) } }
  do {
    let args = try plan.arguments(in: scratch, displays: displays)
    let initial = board.changeCount
    let status = try launch(args)
    // Only consider results in this invocation's private scratch directory.
    let results = try manager.contentsOfDirectory(at: scratch, includingPropertiesForKeys: nil)
      .filter { $0.lastPathComponent.hasPrefix("capture-") }
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
    keep = !results.isEmpty
    guard status == 0 else {
      throw CaptureError(
        "screencapture exited \(status); check Screen Recording permission for the launching app")
    }
    if results.isEmpty && plan.mode != .display { return [] }  // Escape or Control
    guard results.count == (plan.allDisplays ? displays : 1) else {
      throw CaptureError("unexpected number of images; check active displays and screen access")
    }
    let stamp = time()
    var names: [String] = []
    var images: [NSPasteboardItem] = []
    for file in results {
      let attrs = try manager.attributesOfItem(atPath: file.path)
      guard attrs[.type] as? FileAttributeType == .typeRegular else {
        throw CaptureError("invalid capture result")
      }
      let data = try Data(contentsOf: file, options: .mappedIfSafe)
      let still =
        plan.mode == .record && isQuickTime(data) ? nil : try Still(data, format: plan.format)
      do {
        names.append(
          try save(
            still?.saved ?? data, directory: plan.directory, kind: still == nil ? "rec" : "shot",
            ext: still == nil ? "mov" : plan.format.rawValue, timestamp: stamp))
      } catch { throw CaptureError("cannot save capture: \(error)", status: 4) }
      if let still { images.append(still.item) }
    }
    // All destination files closed successfully. Avoid a second private copy.
    keep = false
    if !images.isEmpty {
      guard board.changeCount == initial else {
        throw CaptureError(
          "saved \(names.joined(separator: ", ")); kept newer clipboard contents", status: 2)
      }
      do { try board.write(images) } catch {
        throw CaptureError(
          "saved \(names.joined(separator: ", ")); clipboard copy failed", status: 3)
      }
    }
    return names
  } catch {
    let message = keep ? "\(error); recover the temporary capture at \(scratch.path)" : "\(error)"
    throw CaptureError(message, status: (error as? CaptureError)?.status ?? 1)
  }
}

#if !TESTING
  @main struct Main {
    static func main() {
      let args = Array(CommandLine.arguments.dropFirst())
      if args.contains("--help") {
        print(
          "Usage: workstation-capture --directory PATH [--format png|jpg|tiff] [--all-displays] display|selection|record"
        )
        print(
          "Use --all-displays only with display. In selection, Space selects a window and Escape cancels."
        )
        return
      }
      do {
        let plan = try CapturePlan(args)
        var total: UInt32 = 1
        if plan.allDisplays {
          guard CGGetActiveDisplayList(0, nil, &total) == .success else {
            throw CaptureError("cannot identify active displays")
          }
        }
        let names = try capture(plan, displays: Int(total), board: ImagePasteboard(board: .general))
        { args in
          let process = Process()
          process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
          process.arguments = args
          process.standardError = FileHandle.nullDevice
          try process.run()
          process.waitUntilExit()
          return process.terminationStatus
        }
        for name in names {
          print("Saved \(name)" + (name.hasSuffix(".mov") ? "" : " and copied it to the clipboard"))
        }
      } catch {
        fputs("workstation-capture: \(error)\n", stderr)
        exit((error as? CaptureError)?.status ?? 1)
      }
    }
  }
#endif
