import AppKit
import Foundation
import Security

private let help = """
Usage: workstation-app-origins [--all] [--json] [--deep] [--release DIR]
                               [--system-app NAME ID VERSION TEAM]...
Compare the Nix Applications directory with Home Manager Apps, /Applications,
~/Applications and the running copies of those apps. No settings change.
--all       Include matching and unselected apps in the text report.
--json      Include the whole inventory in a versioned JSON report.
--deep      Inspect more than one level of app folders. This may take longer.
--release   Defaults to ~/.nix-profile/Applications.
--system-app   Expect NAME.app in /Applications under its publisher's team ID.
Example: workstation-app-origins --all
Exit 0 for no findings, 1 for findings, 2 for an invalid or unavailable input.
"""

struct Failure: Error {
  let message: String
  init(_ message: String) { self.message = message }
}

struct SystemApp {
  let name, id, version, team: String

  init(_ name: String, _ id: String, _ version: String, _ team: String) throws {
    guard !name.lowercased().hasSuffix(".app"),
          name.range(of: #"^[A-Za-z0-9][A-Za-z0-9 ._+-]*\z"#, options: .regularExpression) != nil,
          id.range(of: #"^[A-Za-z0-9.-]+\z"#, options: .regularExpression) != nil,
          !version.isEmpty, team.range(of: #"^[A-Z0-9]{10}\z"#, options: .regularExpression) != nil
    else { throw Failure("Expected --system-app NAME ID VERSION TEAM. Use a plain app name without .app.") }
    self.name = name
    self.id = id
    self.version = version
    self.team = team
  }

  // Restrict this check to signature metadata. No executable or resource scan.
  func matchesSigner(at path: URL) -> Bool {
    let rule = """
      anchor apple generic and identifier "\(id)" and certificate leaf[subject.OU] = "\(team)"
      and certificate leaf[field.1.2.840.113635.100.6.1.13] exists
      """
    var code: SecStaticCode?
    var requirement: SecRequirement?
    guard SecStaticCodeCreateWithPath(path as CFURL, [], &code) == errSecSuccess, let code,
          SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess,
          let requirement else { return false }
    let flags = SecCSFlags(rawValue: kSecCSBasicValidateOnly | kSecCSCheckAllArchitectures)
    return SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
  }
}

struct Metadata: Encodable {
  let id: String
  let version, build: String?

  init(id: String, version: String?, build: String? = nil) {
    self.id = id
    self.version = version
    self.build = build
  }

  var display: String {
    if let version, let build, version != build { return "\(version) (build \(build))" }
    return version ?? build ?? "unknown version"
  }

  static func read(_ bundle: URL) -> Self? {
    let info = bundle.appendingPathComponent("Contents/Info.plist")
    guard info.resolvingSymlinksInPath().path == info.path,
          let attrs = try? info.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
          attrs.isRegularFile == true, let size = attrs.fileSize, size <= 4_194_304,
          let data = try? Data(contentsOf: info),
          let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
          let id = plist["CFBundleIdentifier"] as? String, !id.isEmpty else { return nil }
    func value(_ key: String) -> String? {
      let field = (plist[key] as? String) ?? (plist[key] as? NSNumber)?.stringValue
      return field?.isEmpty == false ? field : nil
    }
    return Metadata(id: id, version: value("CFBundleShortVersionString"), build: value("CFBundleVersion"))
  }
}

struct Running {
  let id: String
  let bundle: URL?

  static func snapshot() -> [Running] {
    NSWorkspace.shared.runningApplications.compactMap { app in
      guard let id = app.bundleIdentifier, !app.isTerminated else { return nil }
      // Prefer the executable location if Launch Services still has an old registration.
      if let dir = app.executableURL?.deletingLastPathComponent(), dir.lastPathComponent == "MacOS",
         dir.deletingLastPathComponent().lastPathComponent == "Contents" {
        return Running(id: id, bundle: dir.deletingLastPathComponent().deletingLastPathComponent())
      }
      return Running(id: id, bundle: app.bundleURL)
    }
  }
}

struct Expected: Encodable {
  let path: String
  let info: Metadata
  let team: String?
}

struct Copy: Encodable {
  let path: String
  let info: Metadata
  let running: Bool
}

struct App: Encodable {
  let id: String
  let expected: Expected?
  let copies: [Copy]
  let issues: [String]
}

struct Report: Encodable {
  let schemaVersion = 1
  let apps: [App]
  let unreadable: [String]
  var findings: Int { apps.filter { !$0.issues.isEmpty }.count + unreadable.count }

  func printText(all: Bool) {
    // File names and metadata are untrusted display text.
    func line(_ text: String) {
      print(text.components(separatedBy: .controlCharacters.union(.newlines)).joined(separator: "�"))
    }
    line("\(apps.count) bundle ID\(apps.count == 1 ? "" : "s") · \(apps.filter { $0.expected != nil }.count) selected · \(findings) for review")
    for app in apps where all || !app.issues.isEmpty {
      let state = app.expected == nil ? "outside profile" : "matched"
      line("\(app.id) · " + (app.issues.isEmpty ? state : app.issues.joined(separator: ", ")))
      if let target = app.expected, !app.issues.isEmpty {
        line("  expect \(target.path) · \(target.info.display)")
      }
      for copy in app.copies {
        line("  \(copy.path) · \(copy.info.display)" + (copy.running ? " · running" : ""))
      }
    }
    for path in unreadable { line("unreadable · \(path)") }
  }
}

// Directory identity coalesces aliases without treating two identical installations as one.
private struct Identity: Hashable {
  let device: dev_t
  let inode: ino_t
  init?(_ url: URL) {
    var s = stat()
    guard stat(url.path, &s) == 0 else { return nil }
    device = s.st_dev
    inode = s.st_ino
  }
}

private let managedPath = "~/Applications/Home Manager Apps"
private let fm = FileManager.default

func audit(release: URL, home: URL, system: URL, pins: [SystemApp], running: [Running], deep: Bool = false,
           signer: (SystemApp, URL) -> Bool = { $0.matchesSigner(at: $1) }) throws -> Report {
  let user = home.appendingPathComponent("Applications")
  let managed = user.appendingPathComponent("Home Manager Apps")
  let applicationRoots = [system, user].map { $0.resolvingSymlinksInPath().path + "/" }
  let releaseRoot = release.resolvingSymlinksInPath().path + "/"
  var unreadable: [String] = []
  var seen = Set<Identity>()
  var expected: [String: Expected] = [:]
  var copies: [String: [Copy]] = [:]
  var matched = Set<Int>()
  var failedSigner = Set<String>()

  func add(_ target: Expected) throws {
    guard expected[target.info.id] == nil, !expected.values.contains(where: { $0.path == target.path })
      else { throw Failure("Two profile entries select the same bundle ID or path.") }
    expected[target.info.id] = target
  }

  func scan(_ root: URL, _ label: String, profile: Bool = false, descend: Bool = true) throws {
    let root = root.resolvingSymlinksInPath()
    guard let identity = Identity(root) else { unreadable.append(label); return }
    guard seen.insert(identity).inserted else { return }
    let children: [URL]
    do {
      children = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                                            options: .skipsHiddenFiles)
    } catch { unreadable.append(label); return }
    for child in children.sorted(by: { $0.path < $1.path }) {
      let name = child.lastPathComponent
      let path = label + "/" + name
      let ext = child.pathExtension.lowercased()
      guard !["noindex", "framework", "bundle", "xpc", "pkg", "appex"].contains(ext) else { continue }
      let attrs = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
      if ext != "app" {
        if (descend || deep) && attrs?.isDirectory == true && attrs?.isSymbolicLink == false {
          try scan(child, path, profile: profile, descend: false)
        }
        continue
      }
      let resolved = child.resolvingSymlinksInPath()
      // Count a link at the real installation. Nix itself uses links into the store.
      let linkedInside = profile ? resolved.path.hasPrefix(releaseRoot)
        : applicationRoots.contains { resolved.path.hasPrefix($0) }
      if attrs?.isSymbolicLink == true && linkedInside && Identity(resolved) != nil {
        continue
      }
      if attrs?.isSymbolicLink != true && (try? child.resourceValues(forKeys: [.isAliasFileKey]))?.isAliasFile == true {
        continue
      }
      guard linkedInside || resolved.path.hasPrefix("/nix/store/") || resolved.path.hasPrefix(releaseRoot),
            !resolved.pathComponents.contains(where: { $0.lowercased().hasSuffix(".noindex") }),
            let key = Identity(resolved), let info = Metadata.read(resolved) else {
        unreadable.append(path)
        continue
      }
      if profile {
        guard info.version != nil || info.build != nil else { throw Failure("Profile app has no version or build.") }
        try add(Expected(path: path, info: info, team: nil))
        continue
      }
      guard seen.insert(key).inserted else { continue }
      let active = running.indices.filter {
        running[$0].id == info.id && running[$0].bundle.flatMap(Identity.init) == key
      }
      matched.formUnion(active)
      copies[info.id, default: []].append(Copy(path: path, info: info, running: !active.isEmpty))
      if let pin = pins.first(where: { $0.id == info.id && path == "/Applications/" + $0.name + ".app" }),
         attrs?.isSymbolicLink != false || !signer(pin, resolved) { failedSigner.insert(info.id) }
    }
  }

  try scan(release, managedPath, profile: true)
  guard !expected.isEmpty, unreadable.isEmpty else {
    throw Failure("Incomplete Nix application metadata. Check the Applications directory supplied to --release.")
  }
  for pin in pins {
    try add(Expected(path: "/Applications/" + pin.name + ".app",
                     info: Metadata(id: pin.id, version: pin.version), team: pin.team))
  }
  seen.removeAll()
  try scan(managed, managedPath)
  try scan(system, "/Applications")
  try scan(user, "~/Applications")
  let ids = Set(expected.keys).union(copies.keys)
  let apps = ids.sorted().map { id in
    let actual = copies[id] ?? []
    let target = expected[id]
    var issues: [String] = []
    if actual.count > 1 { issues.append("duplicate") }
    if let target {
      if let present = actual.first(where: { $0.path == target.path }) {
        if present.info.version != target.info.version || (target.team == nil && present.info.build != target.info.build) {
          issues.append("version-mismatch")
        }
      } else { issues.append("missing") }
      if actual.contains(where: { $0.running && $0.path != target.path }) { issues.append("running-elsewhere") }
      if failedSigner.contains(id) { issues.append("signature-unverified") }
    } else if actual.contains(where: { $0.path.hasPrefix(managedPath + "/") }) {
      issues.append("unexpected-managed-app")
    }
    if running.indices.contains(where: { running[$0].id == id && !matched.contains($0) }) {
      issues.append("running-unmatched")
    }
    return App(id: id, expected: target, copies: actual, issues: issues)
  }
  return Report(apps: apps, unreadable: unreadable)
}

#if !TESTING
@main struct Main {
  static func main() {
    do {
      let home = fm.homeDirectoryForCurrentUser
      var release = home.appendingPathComponent(".nix-profile/Applications")
      var json = false, all = false, deep = false
      var pins: [SystemApp] = []
      var args = CommandLine.arguments.dropFirst().makeIterator()
      while let arg = args.next() {
        switch arg {
        case "--help", "-h": print(help); return
        case "--version": print("workstation-app-origins 1.0.0"); return
        case "--json": json = true
        case "--all": all = true
        case "--deep": deep = true
        case "--release":
          guard let path = args.next() else { throw Failure("Expected --release DIR.") }
          release = URL(fileURLWithPath: path)
        case "--system-app":
          guard let name = args.next(), let id = args.next(), let version = args.next(), let team = args.next()
            else { throw Failure("Expected --system-app NAME ID VERSION TEAM.") }
          pins.append(try SystemApp(name, id, version, team))
        default: throw Failure("Unknown option. Use --help.")
        }
      }
      let running = Running.snapshot()
      guard !running.isEmpty else { throw Failure("Could not enumerate running apps. Try a logged-in desktop session.") }
      let result = try audit(release: release, home: home, system: URL(fileURLWithPath: "/Applications"),
                             pins: pins, running: running, deep: deep)
      if json {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        FileHandle.standardOutput.write(try encoder.encode(result) + Data([10]))
      } else { result.printText(all: all) }
      if result.findings > 0 { exit(1) }
    } catch {
      let message = (error as? Failure)?.message ?? "Could not produce the app inventory."
      FileHandle.standardError.write(Data((message + "\n").utf8))
      exit(2)
    }
  }
}
#endif
