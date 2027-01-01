import AppKit
import Foundation
import Security

private let help = """
Usage: workstation-app-origins [--all] [--json] [--deep] [--release DIR]
                               [--system-app NAME ID VERSION TEAM [--secondary-path PATH]...]...
Compare the Nix Applications directory with Home Manager Apps, /Applications,
~/Applications and the running copies of those apps. No settings change.
--all       Include matching and unselected apps in the text report.
--json      Include the whole inventory in a versioned JSON report.
--deep      Inspect more than one level of app folders. This may take longer.
--release   Defaults to ~/.nix-profile/Applications.
--system-app   Expect NAME.app in /Applications under its publisher's team ID.
--secondary-path   Optional exact ~/Library/Application Support/.../*.app path for the preceding system app.
Example: workstation-app-origins --all
Exit 0 for no findings, 1 for findings, 2 for an invalid or unavailable input.
"""

struct Failure: Error {
  let message: String
  init(_ message: String) { self.message = message }
}

struct SystemApp {
  let name, id, version, team: String
  private(set) var secondaryPaths: [String] = []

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

  mutating func addSecondary(_ label: String) throws {
    // Accept one literal bundle at a time. Never enumerate Application Support.
    let parts = label.components(separatedBy: "/")
    guard parts.count >= 5, parts.prefix(3) == ["~", "Library", "Application Support"],
          parts.last?.hasSuffix(".app") == true,
          parts.dropFirst(3).allSatisfy({ part in
            part.range(of: #"^[A-Za-z0-9][A-Za-z0-9 ._+-]*\z"#, options: .regularExpression) != nil
              && !part.hasSuffix(" ") && !part.hasSuffix(".") && !part.lowercased().hasSuffix(".noindex")
          }),
          !parts.dropLast().contains(where: { $0.lowercased().hasSuffix(".app") })
    else { throw Failure("Expected a literal app path under ~/Library/Application Support/<vendor>/.") }
    secondaryPaths.append(label)
  }

  // Require full signature checks before treating a second copy as intentional.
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
    let checks = secondaryPaths.isEmpty ? kSecCSBasicValidateOnly : kSecCSStrictValidate | kSecCSCheckNestedCode
    let flags = SecCSFlags(rawValue: checks | kSecCSCheckAllArchitectures)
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

  static func read(_ bundle: URL) throws -> Self {
    let info = bundle.appendingPathComponent("Contents/Info.plist")
    guard info.resolvingSymlinksInPath().path == info.path else { throw Failure("redirected-plist") }
    var status = stat()
    guard lstat(info.path, &status) == 0 else {
      guard errno == ENOENT else { throw Failure("inaccessible") }
      // Identify a wrapped layout by the literal link only. Never follow it.
      let marker = bundle.appendingPathComponent("WrappedBundle", isDirectory: false)
      if let target = try? fm.destinationOfSymbolicLink(atPath: marker.path),
         target.range(of: #"^Wrapper/[^/.][^/]*[.]app\z"#, options: .regularExpression) != nil {
        throw Failure("wrapped-layout")
      }
      throw Failure("missing-plist")
    }
    guard status.st_mode & S_IFMT != S_IFLNK else { throw Failure("redirected-plist") }
    guard status.st_mode & S_IFMT == S_IFREG else { throw Failure("nonregular-plist") }
    guard status.st_size <= 4_194_304 else { throw Failure("oversized-plist") }
    let data = try Data(contentsOf: info)
    var format = PropertyListSerialization.PropertyListFormat.xml
    guard let plist = try? PropertyListSerialization.propertyList(from: data, format: &format) as? [String: Any]
      else { throw Failure("invalid-plist") }
    guard let id = plist["CFBundleIdentifier"] as? String, !id.isEmpty else {
      // The plist reader accepts some malformed XML. Refine the reason only
      // for existing failures so valid installations keep the same behavior.
      if format == .xml {
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        if !parser.parse() || parser.parserError != nil { throw Failure("invalid-plist") }
      }
      throw Failure("missing-bundle-id")
    }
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
  let secondaryPaths: [String]
}

struct Copy: Encodable {
  let path: String
  let info: Metadata
  let running: Bool
  let approvedSecondary: Bool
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
  let unreadableReasons: [String: String]?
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
        line("  \(copy.path) · \(copy.info.display)"
          + (copy.approvedSecondary ? " · verified secondary" : "") + (copy.running ? " · running" : ""))
      }
    }
    for path in unreadable { line("unreadable · \(path) · \(unreadableReasons?[path] ?? "inaccessible")") }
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

// A missing optional copy is normal before the app has been used. A broken
// link, inaccessible directory or unreadable bundle needs explicit review.
private func secondaryBundle(_ label: String, home: URL) throws -> URL? {
  var url = home.resolvingSymlinksInPath()
  for part in label.components(separatedBy: "/").dropFirst() {
    url.appendPathComponent(part, isDirectory: true)
    var status = stat()
    if lstat(url.path, &status) != 0 {
      if errno == ENOENT { return nil }
      throw Failure("inaccessible")
    }
    guard status.st_mode & S_IFMT == S_IFDIR else { throw Failure("invalid-support-path") }
  }
  return url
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
  var reasons: [String: String] = [:]
  func record(_ label: String, _ reason: String = "inaccessible") {
    unreadable.append(label)
    reasons[label] = reason
  }
  var seen = Set<Identity>()
  var expected: [String: Expected] = [:]
  var copies: [String: [Copy]] = [:]
  var matched = Set<Int>()
  var failedSigner = Set<String>()
  var failedSecondary = Set<String>()
  var wrongVersion = Set<String>()

  func add(_ target: Expected) throws {
    guard expected[target.info.id] == nil, !expected.values.contains(where: { $0.path == target.path })
      else { throw Failure("Two profile entries select the same bundle ID or path.") }
    expected[target.info.id] = target
  }

  func scan(_ root: URL, _ label: String, profile: Bool = false, descend: Bool = true) throws {
    let root = root.resolvingSymlinksInPath()
    guard let identity = Identity(root) else { record(label); return }
    guard seen.insert(identity).inserted else { return }
    let children: [URL]
    do {
      children = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                                            options: .skipsHiddenFiles)
    } catch { record(label); return }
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
            !resolved.pathComponents.contains(where: { $0.lowercased().hasSuffix(".noindex") }) else {
        record(path, "outside-scan-roots")
        continue
      }
      guard let key = Identity(resolved) else { record(path); continue }
      let info: Metadata
      do { info = try Metadata.read(resolved) }
      catch { record(path, (error as? Failure)?.message ?? "inaccessible"); continue }
      if profile {
        guard info.version != nil || info.build != nil else { throw Failure("Profile app has no version or build.") }
        try add(Expected(path: path, info: info, team: nil, secondaryPaths: []))
        continue
      }
      guard seen.insert(key).inserted else { continue }
      let active = running.indices.filter {
        running[$0].id == info.id && running[$0].bundle.flatMap(Identity.init) == key
      }
      matched.formUnion(active)
      copies[info.id, default: []].append(Copy(path: path, info: info, running: !active.isEmpty, approvedSecondary: false))
      if let pin = pins.first(where: { $0.id == info.id && path == "/Applications/" + $0.name + ".app" }),
         attrs?.isSymbolicLink != false || !signer(pin, resolved) { failedSigner.insert(info.id) }
    }
  }

  try scan(release, managedPath, profile: true)
  guard !expected.isEmpty, unreadable.isEmpty else {
    throw Failure("Incomplete Nix application metadata. Check the Applications directory supplied to --release.")
  }
  var declaredPaths = Set<String>()
  for pin in pins {
    for path in pin.secondaryPaths {
      guard declaredPaths.insert(path.lowercased()).inserted else {
        throw Failure("Two entries select the same secondary app path.")
      }
    }
    try add(Expected(path: "/Applications/" + pin.name + ".app",
                     info: Metadata(id: pin.id, version: pin.version), team: pin.team,
                     secondaryPaths: pin.secondaryPaths))
  }
  seen.removeAll()
  try scan(managed, managedPath)
  try scan(system, "/Applications")
  try scan(user, "~/Applications")
  for pin in pins where !pin.secondaryPaths.isEmpty {
    let primary = copies[pin.id]?.first { $0.path == expected[pin.id]?.path }
    let primaryOK = primary?.info.version == pin.version && !failedSigner.contains(pin.id)
    for label in pin.secondaryPaths {
      let url: URL
      let key: Identity
      let info: Metadata
      do {
        guard let found = try secondaryBundle(label, home: home) else { continue }
        url = found
        guard let identity = Identity(url), seen.insert(identity).inserted else { throw Failure("invalid-support-path") }
        key = identity
        info = try Metadata.read(url)
        guard info.id == pin.id else { throw Failure("unexpected-bundle-id") }
      } catch {
        failedSecondary.insert(pin.id)
        record(label, (error as? Failure)?.message ?? "inaccessible")
        continue
      }
      let signed = signer(pin, url)
      let sameVersion = info.version == pin.version && info.build == primary?.info.build
      let approved = primaryOK && sameVersion && signed
      if !signed { failedSigner.insert(pin.id) }
      if !sameVersion && primary != nil { wrongVersion.insert(pin.id) }
      if !approved { failedSecondary.insert(pin.id) }
      let active = running.indices.filter { i in
        guard running[i].id == pin.id, let path = running[i].bundle else { return false }
        return path.standardizedFileURL.path == url.standardizedFileURL.path && Identity(path) == key
      }
      matched.formUnion(active)
      copies[pin.id, default: []].append(Copy(path: label, info: info, running: !active.isEmpty,
                                             approvedSecondary: approved))
    }
  }
  let ids = Set(expected.keys).union(copies.keys)
  let apps = ids.sorted().map { id in
    let actual = copies[id] ?? []
    let target = expected[id]
    var issues: [String] = []
    if actual.filter({ !$0.approvedSecondary }).count > 1 { issues.append("duplicate") }
    if let target {
      if let present = actual.first(where: { $0.path == target.path }) {
        if wrongVersion.contains(id) || present.info.version != target.info.version
            || (target.team == nil && present.info.build != target.info.build) {
          issues.append("version-mismatch")
        }
      } else { issues.append("missing") }
      if failedSecondary.contains(id) { issues.append("secondary-unverified") }
      if actual.contains(where: { $0.running && !$0.approvedSecondary && $0.path != target.path }) {
        issues.append("running-elsewhere")
      }
      if failedSigner.contains(id) { issues.append("signature-unverified") }
    } else if actual.contains(where: { $0.path.hasPrefix(managedPath + "/") }) {
      issues.append("unexpected-managed-app")
    }
    if running.indices.contains(where: { running[$0].id == id && !matched.contains($0) }) {
      issues.append("running-unmatched")
    }
    return App(id: id, expected: target, copies: actual, issues: issues)
  }
  return Report(apps: apps, unreadable: unreadable, unreadableReasons: reasons.isEmpty ? nil : reasons)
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
        case "--version": print("workstation-app-origins 1.1.0"); return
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
        case "--secondary-path":
          guard !pins.isEmpty, let path = args.next() else {
            throw Failure("Expected --system-app before --secondary-path PATH.")
          }
          try pins[pins.count - 1].addSecondary(path)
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
