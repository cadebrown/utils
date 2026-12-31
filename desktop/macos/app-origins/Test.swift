import Foundation

@main struct Tests {
  static func main() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: root) }
    let home = root.appendingPathComponent("Home")
    let user = home.appendingPathComponent("Applications")
    let managed = user.appendingPathComponent("Home Manager Apps")
    let system = root.appendingPathComponent("Applications")
    let release = root.appendingPathComponent("release")
    try fm.createDirectory(at: system, withIntermediateDirectories: false)

    @discardableResult
    func put(_ path: URL, id: String = "org.example.demo", version: String = "1.0",
             build: String = "3") throws -> URL {
      let contents = path.appendingPathComponent("Contents")
      try fm.createDirectory(at: contents, withIntermediateDirectories: true)
      let values = ["CFBundleIdentifier": id, "CFBundleShortVersionString": version, "CFBundleVersion": build]
      let data = try PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0)
      try data.write(to: contents.appendingPathComponent("Info.plist"))
      return path
    }

    func report(_ active: [Running] = [], deep: Bool = false) throws -> Report {
      try audit(release: release, home: home, system: system, pins: [], running: active, deep: deep)
    }

    do {
      _ = try report()
      fatalError("A missing release must not match")
    } catch is Failure {}
    let input = try put(release.appendingPathComponent("Demo.app"))
    try fm.createSymbolicLink(at: release.appendingPathComponent("Link.app"), withDestinationURL: input)
    let demo = try put(managed.appendingPathComponent("Demo.app"))
    let live = Running(id: "org.example.demo", bundle: demo)
    try fm.createSymbolicLink(at: user.appendingPathComponent("Another Name.app"), withDestinationURL: demo)
    try put(system.appendingPathComponent("Backup.noindex/Demo.app"))
    try put(system.appendingPathComponent(".hidden/Demo.app"))
    try put(demo.appendingPathComponent("Contents/Helpers/Demo.app"))
    var result = try report([live])
    precondition(result.findings == 0 && result.apps.count == 1)
    precondition(result.apps[0].copies.count == 1 && result.apps[0].copies[0].running)
    let encoded = try JSONEncoder().encode(result)
    let json = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
    precondition(json["schemaVersion"] as? Int == 1)
    precondition(!String(decoding: encoded, as: UTF8.self).contains(root.lastPathComponent))

    // A pair of links to a profile app share one installed identity.
    let linked = try put(release.appendingPathComponent("Linked.app"), id: "org.example.linked")
    let linkedCopy = managed.appendingPathComponent("Linked.app")
    let alias = system.appendingPathComponent("Link.app")
    try fm.createSymbolicLink(at: linkedCopy, withDestinationURL: linked)
    try fm.createSymbolicLink(at: alias, withDestinationURL: linked)
    result = try report([Running(id: "org.example.linked", bundle: alias)])
    precondition(result.findings == 0 && result.apps[1].copies.count == 1 && result.apps[1].copies[0].running)
    for path in [linkedCopy, alias, linked] { try fm.removeItem(at: path) }

    let old = try put(system.appendingPathComponent("Tools/Old Name.app"), version: "0.9")
    let stale = Running(id: "org.example.demo", bundle: old)
    result = try report([stale])
    precondition(result.apps[0].issues == ["duplicate", "running-elsewhere"])
    precondition(result.apps[0].copies.filter(\.running).map(\.path) == ["/Applications/Tools/Old Name.app"])
    print("Synthetic duplicate")
    result.printText(all: false)
    try fm.moveItem(at: old, to: root.appendingPathComponent("Old Name.retired"))
    result = try report([stale])
    precondition(result.apps[0].issues == ["running-unmatched"])
    result = try report([live])
    precondition(result.findings == 0)

    try put(demo, build: "4")
    result = try report([live])
    precondition(result.apps[0].issues == ["version-mismatch"])
    try put(demo, id: "org.example.other")
    result = try report()
    precondition(result.apps.map(\.issues) == [["missing"], ["unexpected-managed-app"]])
    try put(demo)
    try put(system.appendingPathComponent("Tools/Extras/Nested.app"))
    result = try report()
    precondition(result.findings == 0)
    result = try report(deep: true)
    precondition(result.apps[0].issues == ["duplicate"])
    let invalid = user.appendingPathComponent("Invalid.app/Contents")
    try fm.createDirectory(at: invalid, withIntermediateDirectories: true)
    try Data([1, 2, 3]).write(to: invalid.appendingPathComponent("Info.plist"))
    result = try report()
    precondition(result.unreadable == ["~/Applications/Invalid.app"])
    try fm.removeItem(at: invalid.deletingLastPathComponent())

    let escaped = user.appendingPathComponent("Elsewhere.app")
    let unlisted = try put(root.appendingPathComponent("Elsewhere.app"), id: "org.example.private")
    try fm.createSymbolicLink(at: escaped, withDestinationURL: unlisted)
    result = try report()
    precondition(result.apps.count == 1 && result.unreadable == ["~/Applications/Elsewhere.app"])
    try fm.removeItem(at: escaped)

    let vendor = try SystemApp("Vendor", "org.example.vendor", "1.0", "A123456789")
    let bundle = try put(system.appendingPathComponent("Vendor.app"), id: vendor.id)
    func signed(_ valid: Bool) throws -> Report {
      try audit(release: release, home: home, system: system, pins: [vendor], running: []) { app, path in
        valid && app.team == vendor.team && path.path == bundle.resolvingSymlinksInPath().path
      }
    }
    result = try signed(true)
    precondition(result.findings == 0)
    result = try signed(false)
    precondition(result.apps.last?.issues == ["signature-unverified"])
    do {
      _ = try SystemApp("Vendor", "org.example.vendor", "1.0", "injected\"")
      fatalError("Invalid team should fail")
    } catch is Failure {}
    try put(release.appendingPathComponent("Duplicate.app"))
    do {
      _ = try report()
      fatalError("Ambiguous release should fail")
    } catch is Failure {}
    print("Synthetic application origin checks passed.")
  }
}
