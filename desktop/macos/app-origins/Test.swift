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
    precondition(json["schemaVersion"] as? Int == 1 && json["unreadableReasons"] == nil)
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
    let plist = invalid.appendingPathComponent("Info.plist")
    func expectReason(_ reason: String) throws {
      let report = try report()
      let label = "~/Applications/Invalid.app"
      precondition(report.findings == 1 && report.unreadable == [label])
      precondition(report.unreadableReasons == [label: reason])
      let data = try JSONEncoder().encode(report)
      let record = try JSONSerialization.jsonObject(with: data) as! [String: Any]
      precondition(record["unreadable"] as? [String] == [label])
      precondition(record["unreadableReasons"] as? [String: String] == [label: reason])
    }
    try expectReason("missing-plist")
    let marker = invalid.deletingLastPathComponent().appendingPathComponent("WrappedBundle")
    try fm.createSymbolicLink(atPath: marker.path, withDestinationPath: "Wrapper/Example App.app")
    try expectReason("wrapped-layout")
    try fm.removeItem(at: marker)
    try fm.createSymbolicLink(atPath: marker.path, withDestinationPath: "Wrapper/../Other.app")
    try expectReason("missing-plist")
    try fm.removeItem(at: marker)
    try Data([1, 2, 3]).write(to: plist)
    try expectReason("invalid-plist")
    try Data("<plist><dict/></plist><".utf8).write(to: plist)
    try expectReason("invalid-plist")
    try Data("<plist><dict/></plist>".utf8).write(to: plist)
    try expectReason("missing-bundle-id")
    try fm.removeItem(at: plist)
    try fm.createSymbolicLink(at: plist, withDestinationURL: demo.appendingPathComponent("Contents/Info.plist"))
    try expectReason("redirected-plist")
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

    // A vendor can legitimately launch a second signed copy. The primary
    // must still exist and match, even when only the support copy runs.
    let relative = "Library/Application Support/Example Tools/Vendor.app"
    let label = "~/" + relative
    var pinned = vendor
    try pinned.addSecondary(label)
    let support = home.appendingPathComponent(relative, isDirectory: true)
    let activeSupport = Running(id: pinned.id, bundle: support)
    func verify(_ current: [Running] = [], primaryOK: Bool = true, secondaryOK: Bool = true) throws -> App {
      let report = try audit(release: release, home: home, system: system, pins: [pinned], running: current) { app, path in
        guard app.team == vendor.team, app.id == vendor.id else { return false }
        if path.path == bundle.resolvingSymlinksInPath().path { return primaryOK }
        return secondaryOK && path.path == support.resolvingSymlinksInPath().path
      }
      return report.apps.first { $0.id == vendor.id }!
    }
    var own = try verify()
    precondition(own.issues.isEmpty && own.copies.count == 1)
    precondition(own.expected?.secondaryPaths == [label])
    try put(support, id: vendor.id)
    own = try verify([activeSupport])
    precondition(own.issues.isEmpty && own.copies.count == 2)
    precondition(own.copies.filter(\.running).map(\.path) == [label])
    precondition(own.copies.filter(\.approvedSecondary).map(\.path) == [label])
    let proof = try JSONSerialization.jsonObject(with: JSONEncoder().encode(own)) as! [String: Any]
    let rows = proof["copies"] as! [[String: Any]]
    precondition(rows.last?["approvedSecondary"] as? Bool == true)
    precondition((proof["expected"] as! [String: Any])["secondaryPaths"] as? [String] == [label])
    own = try verify([Running(id: vendor.id, bundle: bundle)])
    precondition(own.issues.isEmpty && own.copies.filter(\.running).map(\.path) == ["/Applications/Vendor.app"])

    let unknown = try put(home.appendingPathComponent("Library/Application Support/Other/Vendor.app"), id: vendor.id)
    own = try verify([Running(id: vendor.id, bundle: unknown)])
    precondition(own.copies.count == 2 && !own.copies.contains(where: \.running))
    precondition(own.issues == ["running-unmatched"])
    let third = try put(user.appendingPathComponent("Renamed.app"), id: vendor.id)
    own = try verify([Running(id: vendor.id, bundle: third)])
    precondition(own.issues == ["duplicate", "running-elsewhere"])
    try fm.removeItem(at: third)

    for primaryOK in [true, false] {
      own = try verify([activeSupport], primaryOK: primaryOK, secondaryOK: !primaryOK)
      precondition(own.issues.contains("signature-unverified"))
      precondition(own.issues.contains("secondary-unverified") && own.issues.contains("running-elsewhere"))
      precondition(!own.copies.contains(where: \.approvedSecondary))
    }
    for (version, build) in [("0.9", "3"), ("1.0", "4")] {
      try put(support, id: vendor.id, version: version, build: build)
      own = try verify([activeSupport])
      precondition(own.issues.contains("version-mismatch") && own.issues.contains("duplicate"))
      precondition(!own.copies.contains(where: \.approvedSecondary))
    }
    try put(support, id: "org.example.different")
    own = try verify([activeSupport])
    precondition(own.issues.contains("secondary-unverified") && own.issues.contains("running-unmatched"))
    precondition(own.copies.count == 1)
    try put(support, id: vendor.id)
    try fm.removeItem(at: bundle)
    own = try verify([activeSupport])
    precondition(own.issues.contains("missing") && own.issues.contains("secondary-unverified"))
    precondition(!own.copies.contains(where: \.approvedSecondary))
    try put(bundle, id: vendor.id)

    try fm.removeItem(at: support)
    for link in [unknown, root.appendingPathComponent("missing")] {
      try fm.createSymbolicLink(at: support, withDestinationURL: link)
      own = try verify([activeSupport])
      precondition(own.issues.contains("secondary-unverified") && own.copies.count == 1)
      try fm.removeItem(at: support)
    }
    let parent = support.deletingLastPathComponent()
    try fm.removeItem(at: parent)
    try fm.createSymbolicLink(at: parent, withDestinationURL: unknown.deletingLastPathComponent())
    own = try verify([activeSupport])
    precondition(own.issues.contains("secondary-unverified") && own.copies.count == 1)
    try fm.removeItem(at: parent)

    for invalid in ["/Applications/Vendor.app", "~/Documents/Vendor.app", "~/Library/Application Support/Vendor.app",
                    "~/Library/Application Support/../Vendor.app", "~/Library/Application Support/*/Vendor.app",
                    "~/Library/Application Support/Sample.app/Vendor.app", label + "/Contents", label + "\n"] {
      do {
        var pin = vendor
        try pin.addSecondary(invalid)
        fatalError("Unexpected secondary label accepted")
      } catch is Failure {}
    }
    do {
      var second = try SystemApp("More", "org.example.more", "1.0", "A123456789")
      try second.addSecondary(label)
      _ = try audit(release: release, home: home, system: system, pins: [pinned, second], running: [])
      fatalError("An ambiguous support path must fail")
    } catch is Failure {}

    try put(release.appendingPathComponent("Duplicate.app"))
    do {
      _ = try report()
      fatalError("Ambiguous release should fail")
    } catch is Failure {}
    print("Synthetic application origin checks passed.")
  }
}
