import CoreFoundation
import CryptoKit
import Darwin
import Foundation

struct Failure: Error, CustomStringConvertible {
  let description: String
  init(_ s: String) { description = s }
}
struct Conflict: Error, CustomStringConvertible {
  let description: String
  init(_ s: String) { description = s }
}

// Values are kept in their JSON types; absence is represented separately.
struct Slot: Codable, Equatable {
  var present: Bool
  var value: Value?
  static let missing = Slot(present: false, value: nil)
}
indirect enum Value: Codable, Equatable {
  case bool(Bool)
  case integer(Int64)
  case real(Double)
  case string(String)
  case object([String: Value])
  case array([Value])
  case bytes(Data)
  case date(Date)
  var property: Any {
    switch self {
    case .bool(let v): return v
    case .integer(let v): return v
    case .real(let v): return v
    case .string(let v): return v
    case .object(let v): return v.mapValues(\.property)
    case .array(let v): return v.map(\.property)
    case .bytes(let v): return v
    case .date(let v): return v
    }
  }
  static func from(_ x: Any) throws -> Value {
    if let n = x as? NSNumber {
      if CFGetTypeID(n) == CFBooleanGetTypeID() { return .bool(n.boolValue) }
      if CFNumberIsFloatType((n as CFNumber)) {
        guard n.doubleValue.isFinite else { throw Failure("non-finite preference") }
        return .real(n.doubleValue)
      }
      var integer: Int64 = 0
      guard CFNumberGetValue(n as CFNumber, .sInt64Type, &integer) else {
        throw Failure("integer preference out of range")
      }
      return .integer(integer)
    }
    if let s = x as? String { return .string(s) }
    if let d = x as? [String: Any] { return .object(try d.mapValues { try from($0) }) }
    if let a = x as? [Any] { return .array(try a.map { try from($0) }) }
    if let d = x as? Data { return .bytes(d) }
    if let d = x as? Date { return .date(d) }
    throw Failure("unsupported live preference type")
  }
}
struct Leaf: Codable, Equatable {
  var domain: String
  var key: String
  var path: [String]
  var desired: Value
}
struct Change: Codable {
  var leaf: Leaf
  var before: Slot
  var after: Slot
  var absentParents: [[String]]
}
// Restrict array writes and point-size normalization to Finder's known list views.
// The two direct lists omit ExtendedListViewSettingsV2 in their path.
func finderListField(_ leaf: Leaf) -> String? {
  guard leaf.domain == "com.apple.finder" else { return nil }
  switch leaf.key {
  case "StandardViewSettings", "ComputerViewSettings", "NetworkViewSettings",
       "PackageViewSettings", "SearchRecentsViewSettings", "SearchViewSettings",
       "TrashViewSettings", "FK_StandardViewSettings":
    guard leaf.path.count == 2, leaf.path[0] == "ExtendedListViewSettingsV2" else { return nil }
  case "FK_DefaultListViewSettingsV2", "FK_SearchListViewSettingsV2":
    guard leaf.path.count == 1 else { return nil }
  default: return nil
  }
  return leaf.path.last
}
// Finder can store a point size as a floating-point number even when its
// configured value is an integer. Never round, or change the receipt's types.
func matches(_ actual: Slot, _ expected: Slot, at leaf: Leaf) -> Bool {
  if actual == expected { return true }
  guard let field = finderListField(leaf),
    actual.present, expected.present, let a = actual.value, let b = expected.value
  else { return false }
  func exactPoints(_ value: Value) -> Value {
    if case .real(let n) = value, let i = Int64(exactly: n) { return .integer(i) }
    return value
  }
  func column(_ value: Value) -> Value {
    guard case .object(var fields) = value, let width = fields["width"] else { return value }
    fields["width"] = exactPoints(width)
    return .object(fields)
  }
  switch field {
  case "iconSize", "textSize": return exactPoints(a) == exactPoints(b)
  case "columns":
    guard case .array(let x) = a, case .array(let y) = b else { return false }
    return x.map(column) == y.map(column)
  default: return false
  }
}
struct Receipt: Codable {
  var changes: [Change]
  var baselineBefore: [Leaf]?
  var baselineAfter: [Leaf]
}
struct Plan: Codable {
  var desired: [Leaf]
  var baseline: [Leaf]?
  var observed: [Slot]
  var actions: [String]
}
let encoder: JSONEncoder = {
  let e = JSONEncoder()
  e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
  return e
}()
func data<T: Encodable>(_ x: T) throws -> Data { try encoder.encode(x) }
func identity(_ l: Leaf) -> String {
  ([l.domain, l.key] + l.path).map { "\($0.utf8.count):\($0)" }.joined()
}
enum ArraySchema { case finderColumns, hotkeyParameters }
func arraySchema(_ leaf: Leaf) -> ArraySchema? {
  if finderListField(leaf) == "columns" { return .finderColumns }
  if leaf.domain == "com.apple.symbolichotkeys", leaf.key == "AppleSymbolicHotKeys",
    leaf.path.count == 3, !leaf.path[0].isEmpty,
    leaf.path[0].utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }),
    leaf.path[1] == "value", leaf.path[2] == "parameters"
  {
    return .hotkeyParameters
  }
  return nil
}
func validateArray(_ value: Value, leaf: Leaf, desired: Bool) throws {
  guard let schema = arraySchema(leaf), case .array(let values) = value else {
    throw Failure("arrays are only supported at the documented Finder and symbolic hotkey paths")
  }
  switch schema {
  case .hotkeyParameters:
    guard values.count == 3,
      values.allSatisfy({
        if case .integer = $0 { return true }
        return false
      })
    else {
      throw Failure("symbolic hotkey parameters must contain exactly three integers")
    }
  case .finderColumns:
    var ids = Set<String>()
    let fields: Set<String> = ["identifier", "visible", "ascending", "width"]
    for value in values {
      guard case .object(let column) = value,
        case .string(let identifier)? = column["identifier"], !identifier.isEmpty,
        ids.insert(identifier).inserted,
        case .bool? = column["visible"], case .bool? = column["ascending"],
        let width = column["width"]
      else {
        throw Failure(
          "Finder columns require unique identifiers and valid identifier, visible, ascending and width fields"
        )
      }
      switch width {
      case .integer: break
      case .real where !desired: break
      default: throw Failure("Finder column width must be an integer (or a live real)")
      }
      if desired && Set(column.keys) != fields {
        throw Failure(
          "desired Finder columns must contain only identifier, visible, ascending and width")
      }
    }
  }
}
func validateLeafValue(_ value: Value, leaf: Leaf, desired: Bool) throws {
  if leaf.domain == BrowserDefaults.scope {
    guard BrowserDefaults.manages(leaf), case .bool = value else {
      throw Failure("Only the supported Safari toggles are valid for this scope")
    }
  }
  switch value {
  case .bool, .integer, .real, .string:
    guard arraySchema(leaf) == nil else {
      throw Failure("expected an array at a managed array path")
    }
  case .array: try validateArray(value, leaf: leaf, desired: desired)
  default: throw Failure("unsupported managed value type")
  }
}
// These arrays are replaced as units. Refuse a Finder replacement if it would
// discard a local column or any unknown field; the receipt retains exact types.
func checkArrayReplacement(_ leaf: Leaf, before: Slot) throws {
  guard arraySchema(leaf) == .finderColumns, before.present,
    case .array(let live)? = before.value, case .array(let target) = leaf.desired
  else { return }
  var targets: [String: [String: Value]] = [:]
  for case .object(let column) in target {
    if case .string(let id)? = column["identifier"] { targets[id] = column }
  }
  for case .object(let column) in live {
    guard case .string(let id)? = column["identifier"], let desired = targets[id],
      Set(column.keys).isSubset(of: Set(desired.keys))
    else {
      throw Failure(
        "Finder columns contain local columns or fields that replacement would lose; reconcile them manually or leave this array unmanaged"
      )
    }
  }
}
func flatten(_ desired: [String: [String: Value]]) throws -> [Leaf] {
  var out: [Leaf] = []
  func walk(_ domain: String, _ key: String, _ path: [String], _ v: Value) throws {
    if case .object(let dict) = v {
      guard !dict.isEmpty else { throw Failure("empty dictionaries are not managed leaves") }
      for k in dict.keys.sorted() { try walk(domain, key, path + [k], dict[k]!) }
    } else {
      let leaf = Leaf(domain: domain, key: key, path: path, desired: v)
      try validateLeafValue(v, leaf: leaf, desired: true)
      out.append(leaf)
    }
  }
  for domain in desired.keys.sorted() {
    for key in desired[domain]!.keys.sorted() { try walk(domain, key, [], desired[domain]![key]!) }
  }
  return out
}
func at(_ root: Slot, _ path: [String]) throws -> Slot {
  var current = root
  for part in path {
    guard current.present else { return .missing }
    guard case .object(let d)? = current.value else {
      throw Failure("a managed dictionary path contains a non-dictionary")
    }
    current = d[part].map { Slot(present: true, value: $0) } ?? .missing
  }
  return current
}
func set(
  _ root: Slot, _ path: ArraySlice<String>, _ slot: Slot, prune: [[String]] = [],
  prefix: [String] = []
) throws -> Slot {
  guard let part = path.first else { return slot }
  var dict: [String: Value]
  if !root.present {
    dict = [:]
  } else if case .object(let d)? = root.value {
    dict = d
  } else {
    throw Failure("a managed dictionary path contains a non-dictionary")
  }
  let child = dict[part].map { Slot(present: true, value: $0) } ?? .missing
  let updated = try set(child, path.dropFirst(), slot, prune: prune, prefix: prefix + [part])
  if updated.present {
    guard let value = updated.value else { throw Failure("invalid value") }
    dict[part] = value
  } else {
    dict.removeValue(forKey: part)
  }
  // Remove only empty dictionaries that this transaction created.
  if dict.isEmpty && prune.contains(prefix) { return .missing }
  return Slot(present: true, value: .object(dict))
}
// A distinct name keeps host-local and all-host values in separate
// baseline and rollback slots, even when the preference key is identical.
let localGlobalDomain = "NSGlobalDomain@CurrentHost"
func domainID(_ d: String) -> CFString {
  if d == BrowserDefaults.scope { return BrowserDefaults.domain as CFString }
  return d == "NSGlobalDomain" || d == localGlobalDomain ? kCFPreferencesAnyApplication : d as CFString
}
func hostID(_ d: String) -> CFString {
  d == localGlobalDomain ? kCFPreferencesCurrentHost : kCFPreferencesAnyHost
}
// The macOS defaults utility resolves Safari's application container. A
// direct CFPreferences call from this process can reach a different plist.
// Only the declared Boolean keys go through this path. Never import a domain.
enum BrowserDefaults {
  static let domain = "com.apple.Safari"
  static let scope = domain + "@Container"
  static let keys: Set<String> = [
    "ShowFullURLInSmartSearchField", "IncludeDevelopMenu",
    "WebKitDeveloperExtrasEnabledPreferenceKey", "WebKitPreferences.developerExtrasEnabled",
  ]
  static func manages(_ leaf: Leaf) -> Bool {
    leaf.domain == scope && leaf.path.isEmpty && keys.contains(leaf.key)
  }
  static func run(_ arguments: [String]) throws -> Data {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
    task.arguments = arguments
    task.standardInput = FileHandle.nullDevice
    task.standardError = FileHandle.nullDevice
    let output = Pipe()
    task.standardOutput = output
    try task.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    guard task.terminationReason == .exit, task.terminationStatus == 0 else {
      throw Failure("Cannot access Safari preferences. Check the app and local permissions.")
    }
    return data
  }
  static func selected(_ key: String, from data: Data) throws -> Slot {
    guard keys.contains(key),
      let values = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
    else { throw Failure("Cannot read the selected Safari preference") }
    guard let item = values[key] else { return .missing }
    let value = try Value.from(item)
    guard case .bool = value else {
      throw Failure("Unexpected type for Safari preference \(key). Review it before applying.")
    }
    return Slot(present: true, value: value)
  }
  static func arguments(_ key: String, _ slot: Slot) throws -> [String] {
    guard keys.contains(key) else { throw Failure("Unexpected Safari preference") }
    if !slot.present { return ["delete", domain, key] }
    guard case .bool(let on)? = slot.value else { throw Failure("Expected a Safari toggle") }
    return ["write", domain, key, "-bool", on ? "true" : "false"]
  }
}
func readRoot(_ leaf: Leaf) throws -> Slot {
  if BrowserDefaults.manages(leaf) {
    return try BrowserDefaults.selected(leaf.key, from: BrowserDefaults.run(["export", BrowserDefaults.domain, "-"]))
  }
  guard
    let value = CFPreferencesCopyValue(
      leaf.key as CFString, domainID(leaf.domain), kCFPreferencesCurrentUser, hostID(leaf.domain))
  else { return .missing }
  return Slot(present: true, value: try Value.from(value))
}
func forced(_ l: Leaf) -> Bool {
  CFPreferencesAppValueIsForced(l.key as CFString, domainID(l.domain))
}
func writeRoot(_ l: Leaf, _ root: Slot) throws {
  guard !forced(l) else { throw Failure("managed policy prevents changing \(l.domain)/\(l.key)") }
  guard !root.present || root.value != nil else { throw Failure("invalid value") }
  if BrowserDefaults.manages(l) {
    _ = try BrowserDefaults.run(BrowserDefaults.arguments(l.key, root))
    return
  }
  CFPreferencesSetValue(
    l.key as CFString, root.value.map { $0.property as CFPropertyList }, domainID(l.domain),
    kCFPreferencesCurrentUser, hostID(l.domain))
  guard
    CFPreferencesSynchronize(domainID(l.domain), kCFPreferencesCurrentUser, hostID(l.domain))
  else { throw Failure("preference synchronization failed") }
}

// All state access is relative to verified directory descriptors. No symlink is followed.
func stateDirectory(create: Bool, home: String) throws -> Int32? {
  guard home.hasPrefix("/"), !home.split(separator: "/").contains("..") else {
    throw Failure("invalid home directory")
  }
  var fd = open("/", O_RDONLY | O_DIRECTORY | O_CLOEXEC)
  guard fd >= 0 else { throw Failure("cannot open root directory") }
  let components =
    home.split(separator: "/").map(String.init) + [".local", "state", "setup", "macos-defaults"]
  for (index, part) in components.enumerated() {
    let isState = index >= components.count - 4
    var next = openat(fd, part, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
    if next < 0 && errno == ENOENT && create && isState {
      guard mkdirat(fd, part, 0o700) == 0 || errno == EEXIST else {
        close(fd)
        throw Failure("cannot create state directory")
      }
      next = openat(fd, part, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
    }
    if next < 0 {
      let missing = errno == ENOENT
      close(fd)
      if missing && !create { return nil }
      throw Failure("cannot securely open state directory")
    }
    if isState {
      var st = stat()
      guard fstat(next, &st) == 0, st.st_uid == getuid(),
        st.st_mode & (index == components.count - 1 ? 0o077 : 0o022) == 0
      else {
        close(next)
        close(fd)
        throw Failure(
          "state path must be user-owned and not writable by others; final directory must be private"
        )
      }
    }
    close(fd)
    fd = next
  }
  return fd
}
func readFile<T: Decodable>(_ fd: Int32, _ name: String, _: T.Type) throws -> T? {
  let f = openat(fd, name, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
  if f < 0 {
    if errno == ENOENT { return nil }
    throw Failure("cannot open private state")
  }
  defer { close(f) }
  var st = stat()
  guard fstat(f, &st) == 0, st.st_mode & S_IFMT == S_IFREG, st.st_uid == getuid(),
    st.st_mode & 0o077 == 0, st.st_size <= 16_000_000
  else { throw Failure("unsafe private state file") }
  var bytes = Data()
  var buffer = [UInt8](repeating: 0, count: 8192)
  while true {
    let n = Darwin.read(f, &buffer, buffer.count)
    if n < 0 {
      if errno == EINTR { continue }
      throw Failure("cannot read private state")
    }
    if n == 0 { break }
    bytes.append(contentsOf: buffer.prefix(n))
  }
  let decoded = try JSONDecoder().decode(T.self, from: bytes)
  func validateLeaves(_ leaves: [Leaf]) throws {
    var seen = Set<String>()
    for leaf in leaves {
      guard seen.insert(identity(leaf)).inserted else {
        throw Failure("duplicate private state leaf")
      }
      try validateLeafValue(leaf.desired, leaf: leaf, desired: true)
    }
  }
  func validateSlot(_ slot: Slot, leaf: Leaf) throws {
    guard slot.present == (slot.value != nil) else { throw Failure("invalid private state slot") }
    if let value = slot.value { try validateLeafValue(value, leaf: leaf, desired: false) }
  }
  if let leaves = decoded as? [Leaf] { try validateLeaves(leaves) }
  if let receipt = decoded as? Receipt {
    try validateLeaves(receipt.baselineAfter)
    if let baseline = receipt.baselineBefore { try validateLeaves(baseline) }
    try validateLeaves(receipt.changes.map(\.leaf))
    for change in receipt.changes {
      try validateSlot(change.before, leaf: change.leaf)
      try validateSlot(change.after, leaf: change.leaf)
      guard change.after == Slot(present: true, value: change.leaf.desired),
        change.absentParents.allSatisfy({
          $0.count < change.leaf.path.count && Array(change.leaf.path.prefix($0.count)) == $0
        })
      else { throw Failure("invalid private state receipt") }
    }
  }
  return decoded
}
func save<T: Encodable>(_ fd: Int32, _ name: String, _ x: T) throws {
  let bytes = try data(x)
  let temp = ".tmp-\(UUID().uuidString)"
  let f = openat(fd, temp, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
  guard f >= 0 else { throw Failure("cannot create private state") }
  defer {
    close(f)
    unlinkat(fd, temp, 0)
  }
  try bytes.withUnsafeBytes { raw in
    var offset = 0
    while offset < raw.count {
      let n = Darwin.write(f, raw.baseAddress!.advanced(by: offset), raw.count - offset)
      if n < 0 && errno == EINTR { continue }
      guard n > 0 else { throw Failure("cannot write private state") }
      offset += n
    }
  }
  guard fsync(f) == 0, renameat(fd, temp, fd, name) == 0, fsync(fd) == 0 else {
    throw Failure("cannot commit private state")
  }
}
func plan(_ desired: [Leaf], _ baseline: [Leaf]?, _ observed: [Slot]) -> Plan {
  var old: [String: Value] = [:]
  for leaf in baseline ?? [] { old[identity(leaf)] = leaf.desired }
  let actions = zip(desired, observed).map { leaf, live -> String in
    let want = Slot(present: true, value: leaf.desired)
    if matches(live, want, at: leaf) { return "unchanged" }
    guard let prior = old[identity(leaf)] else { return live.present ? "conflict" : "create" }
    if prior == leaf.desired { return "preserve-drift" }
    if matches(live, Slot(present: true, value: prior), at: leaf) { return "update" }
    return "conflict"
  }
  return Plan(desired: desired, baseline: baseline, observed: observed, actions: actions)
}
func digest(_ p: Plan) throws -> String {
  SHA256.hash(data: try data(p)).map { String(format: "%02x", $0) }.joined()
}
func show(_ p: Plan) throws {
  for (l, action) in zip(p.desired, p.actions) {
    print(
      "\(([l.domain, l.key] + l.path).map { $0.debugDescription }.joined(separator: "/")): \(action)"
    )
  }
  print("plan-sha256: \(try digest(p))")
}
func loadDesired(_ path: String) throws -> [Leaf] {
  let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path)))
  guard let domains = raw as? [String: [String: Any]] else {
    throw Failure("desired input must map domains to dictionaries")
  }
  return try flatten(domains.mapValues { try $0.mapValues { try Value.from($0) } })
}
func current(_ leaves: [Leaf], _ backend: PreferenceBackend) throws -> [Slot] {
  try leaves.map {
    let slot = try at(backend.read($0), $0.path)
    if let value = slot.value { try validateLeafValue(value, leaf: $0, desired: false) }
    return slot
  }
}
protocol PreferenceBackend {
  func isForced(_ leaf: Leaf) -> Bool
  func read(_ leaf: Leaf) throws -> Slot
  func write(_ leaf: Leaf, _ root: Slot) throws
}
struct LiveBackend: PreferenceBackend {
  func isForced(_ leaf: Leaf) -> Bool { forced(leaf) }
  func read(_ leaf: Leaf) throws -> Slot { try readRoot(leaf) }
  func write(_ leaf: Leaf, _ root: Slot) throws { try writeRoot(leaf, root) }
}
final class MemoryBackend: PreferenceBackend {
  var failAfter: Int?
  func isForced(_ leaf: Leaf) -> Bool { false }
  var roots: [String: Slot] = [:]
  func key(_ leaf: Leaf) -> String {
    identity(Leaf(domain: leaf.domain, key: leaf.key, path: [], desired: leaf.desired))
  }
  func read(_ leaf: Leaf) throws -> Slot { roots[key(leaf)] ?? .missing }
  func write(_ leaf: Leaf, _ root: Slot) throws {
    if let count = failAfter {
      if count == 0 { throw Failure("test interruption") }
      failAfter = count - 1
    }
    roots[key(leaf)] = root
  }
}
func execute(_ changes: [Change], rollback: Bool, backend: PreferenceBackend) throws {
  for c in changes {
    let from = rollback ? c.after : c.before
    let to = rollback ? c.before : c.after
    let root = try backend.read(c.leaf)
    let now = try at(root, c.leaf.path)
    // For recovery, a leaf still at its before value was never written.
    if rollback && matches(now, to, at: c.leaf) { continue }
    guard matches(now, from, at: c.leaf) else {
      throw Failure("managed value changed; replan or resolve before recovery")
    }
    try backend.write(
      c.leaf, set(root, c.leaf.path[...], to, prune: rollback ? c.absentParents : []))
    guard try matches(at(backend.read(c.leaf), c.leaf.path), to, at: c.leaf) else {
      let key = ([c.leaf.domain, c.leaf.key] + c.leaf.path).joined(separator: "/")
      throw Failure("preference verification failed at \(key.debugDescription). Use rollback")
    }
  }
}
func run() throws {
  let args = Array(CommandLine.arguments.dropFirst())
  if args == ["--help"] || args.isEmpty {
    print(
      "Usage: workstation-defaults diff [--from PATH] | apply [--accept-reviewed DIGEST] | rollback | self-test"
    )
    return
  }
  if args == ["self-test"] {
    try selfTest()
    print("self-test passed")
    return
  }
  try reconcile(args, home: NSHomeDirectory(), backend: LiveBackend())
}
func reconcile(_ args: [String], home: String, backend: PreferenceBackend) throws {
  let defaultPath = home + "/.config/setup/templates/macos-defaults.json"
  if args[0] == "diff" {
    guard args.count == 1 || (args.count == 3 && args[1] == "--from") else {
      throw Failure("invalid diff arguments")
    }
    let leaves = try loadDesired(args.count == 3 ? args[2] : defaultPath)
    let fd = try stateDirectory(create: false, home: home)
    defer { if let fd { close(fd) } }
    let baseline = try fd.flatMap { try readFile($0, "baseline.json", [Leaf].self) }
    if let fd, try readFile(fd, "pending.json", Receipt.self) != nil {
      throw Failure("pending transaction: run rollback before continuing")
    }
    let p = try plan(leaves, baseline, current(leaves, backend))
    try show(p)
    if p.actions.contains("conflict") { exit(1) }
    return
  }
  guard args[0] == "apply" || args[0] == "rollback" else { throw Failure("unknown command") }
  guard getuid() != 0, geteuid() != 0 else { throw Failure("writes as root are not supported") }
  guard
    (args[0] == "rollback" && args.count == 1)
      || (args[0] == "apply"
        && (args.count == 1 || (args.count == 3 && args[1] == "--accept-reviewed")))
  else { throw Failure("invalid arguments") }
  guard let fd = try stateDirectory(create: true, home: home) else {
    throw Failure("cannot open state")
  }
  defer { close(fd) }
  let lock = openat(fd, "lock", O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
  guard lock >= 0 else { throw Failure("cannot open state lock") }
  defer { close(lock) }
  var st = stat()
  guard fstat(lock, &st) == 0, st.st_mode & S_IFMT == S_IFREG, st.st_uid == getuid(),
    st.st_mode & 0o077 == 0, flock(lock, LOCK_EX | LOCK_NB) == 0
  else { throw Failure("unsafe or busy state lock") }
  if args[0] == "rollback" {
    let pending = try readFile(fd, "pending.json", Receipt.self)
    guard let receipt = try pending ?? readFile(fd, "receipt.json", Receipt.self) else {
      throw Failure("no receipt to roll back")
    }
    // Check every leaf before touching any; after an interruption either endpoint is acceptable.
    for c in receipt.changes {
      let now = try at(backend.read(c.leaf), c.leaf.path)
      guard matches(now, c.after, at: c.leaf)
        || (pending != nil && matches(now, c.before, at: c.leaf)) else {
        throw Failure("managed value changed since receipt; rollback stopped")
      }
    }
    try save(fd, "pending.json", receipt)
    try execute(receipt.changes.reversed(), rollback: true, backend: backend)
    if let baseline = receipt.baselineBefore {
      try save(fd, "baseline.json", baseline)
    } else {
      guard unlinkat(fd, "baseline.json", 0) == 0 || errno == ENOENT else {
        throw Failure("cannot remove baseline")
      }
    }
    guard unlinkat(fd, "receipt.json", 0) == 0 || errno == ENOENT else {
      throw Failure("cannot remove receipt")
    }
    guard unlinkat(fd, "pending.json", 0) == 0, fsync(fd) == 0 else {
      throw Failure("cannot finalize rollback")
    }
    print("rollback complete")
    return
  }
  guard try readFile(fd, "pending.json", Receipt.self) == nil else {
    throw Failure("pending transaction: run rollback")
  }
  let leaves = try loadDesired(defaultPath)
  let baseline = try readFile(fd, "baseline.json", [Leaf].self)
  let p = try plan(leaves, baseline, current(leaves, backend))
  try show(p)
  let fingerprint = try digest(p)
  if p.actions.contains("conflict") {
    guard args.count == 3, args[2] == fingerprint else {
      throw Conflict("conflicts require the matching reviewed plan digest")
    }
  } else if args.count == 3 && args[2] != fingerprint {
    throw Conflict("reviewed plan digest no longer matches")
  }
  var changes: [Change] = []
  for i in leaves.indices where ["update", "create", "conflict"].contains(p.actions[i]) {
    guard !backend.isForced(leaves[i]) else {
      throw Failure("managed policy prevents changing \(leaves[i].domain)/\(leaves[i].key)")
    }
    try checkArrayReplacement(leaves[i], before: p.observed[i])
    let root = try backend.read(leaves[i])
    var absent: [[String]] = []
    for count in 0..<leaves[i].path.count {
      let prefix = Array(leaves[i].path.prefix(count))
      if try !at(root, prefix).present { absent.append(prefix) }
    }
    changes.append(
      Change(
        leaf: leaves[i], before: p.observed[i],
        after: Slot(present: true, value: leaves[i].desired), absentParents: absent))
  }
  guard try current(leaves, backend) == p.observed else {
    throw Failure("preferences changed since planning; run diff again")
  }
  if changes.isEmpty && baseline == leaves {
    print("apply complete; no changes")
    return
  }
  let receipt = Receipt(changes: changes, baselineBefore: baseline, baselineAfter: leaves)
  try save(fd, "pending.json", receipt)
  try execute(changes, rollback: false, backend: backend)
  try save(fd, "baseline.json", leaves)
  try save(fd, "receipt.json", receipt)
  guard unlinkat(fd, "pending.json", 0) == 0, fsync(fd) == 0 else {
    throw Failure("cannot finalize transaction; run rollback")
  }
  print("apply complete")
}
func selfTest() throws {
  let testKey = "ShowFullURLInSmartSearchField"
  let previous = Leaf(domain: BrowserDefaults.domain, key: testKey, path: [], desired: .bool(true))
  let scoped = Leaf(domain: BrowserDefaults.scope, key: testKey, path: [], desired: .bool(true))
  guard !BrowserDefaults.manages(previous), BrowserDefaults.manages(scoped),
    identity(previous) != identity(scoped),
    (try? flatten([BrowserDefaults.scope: [testKey: .integer(1)]])) == nil,
    (try? flatten([BrowserDefaults.scope: ["unknown": .bool(true)]])) == nil
  else { throw Failure("Safari receipts must retain their original preference scope") }
  let enabled = Slot(present: true, value: .bool(true))
  let sample = try PropertyListSerialization.data(
    fromPropertyList: [testKey: true, "Unrelated": false], format: .binary, options: 0)
  guard try BrowserDefaults.selected(testKey, from: sample) == enabled,
    try BrowserDefaults.selected("IncludeDevelopMenu", from: sample) == .missing,
    try BrowserDefaults.arguments(testKey, enabled) == ["write", "com.apple.Safari", testKey, "-bool", "true"],
    try BrowserDefaults.arguments(testKey, .missing) == ["delete", "com.apple.Safari", testKey],
    (try? BrowserDefaults.arguments("Unrelated", enabled)) == nil,
    (try? BrowserDefaults.arguments(testKey, Slot(present: true, value: .integer(1)))) == nil
  else { throw Failure("Safari preference mapping self-test failed") }
  let scopes = try flatten([
    "NSGlobalDomain": ["example": .integer(0)],
    localGlobalDomain: ["example": .integer(1)],
  ])
  guard scopes.count == 2, scopes[0].domain != scopes[1].domain,
    CFEqual(domainID(scopes[0].domain), domainID(scopes[1].domain)),
    CFEqual(hostID(localGlobalDomain), kCFPreferencesCurrentHost),
    CFEqual(hostID("NSGlobalDomain"), kCFPreferencesAnyHost),
    CFEqual(hostID("example.app"), kCFPreferencesAnyHost)
  else { throw Failure("preference scope self-test failed") }
  func finder(_ name: String, _ value: Value) -> Leaf {
    Leaf(domain: "com.apple.finder", key: "StandardViewSettings",
         path: ["ExtendedListViewSettingsV2", name], desired: value)
  }
  func stored(_ v: Value) -> Slot { Slot(present: true, value: v) }
  let size = finder("iconSize", .integer(16))
  let width = finder("columns", .array([.object(["width": .integer(120)])]))
  for key in ["ComputerViewSettings", "NetworkViewSettings", "PackageViewSettings",
              "SearchRecentsViewSettings", "SearchViewSettings", "TrashViewSettings",
              "FK_StandardViewSettings", "FK_DefaultListViewSettingsV2", "FK_SearchListViewSettingsV2"] {
    let direct = key.hasSuffix("ListViewSettingsV2")
    var leaf = width
    leaf.key = key
    if direct { leaf.path = ["columns"] }
    guard arraySchema(leaf) == .finderColumns,
      matches(stored(.array([.object(["width": .real(120)])])), stored(width.desired), at: leaf)
    else { throw Failure("special Finder list columns were not recognized") }
    leaf.path = direct ? width.path : ["columns"]
    guard arraySchema(leaf) == nil else { throw Failure("unexpected Finder column path allowed") }
  }
  guard plan([size], nil, [stored(.real(16))]).actions == ["unchanged"],
    plan([size], nil, [stored(.real(16.25))]).actions == ["conflict"],
    plan([size], nil, [stored(.bool(true))]).actions == ["conflict"],
    plan([size], [finder("iconSize", .integer(12))], [stored(.real(12))]).actions == ["update"],
    plan([width], nil, [stored(.array([.object(["width": .real(120)])]))]).actions == ["unchanged"],
    plan([width], nil, [stored(.array([.object(["width": .real(120), "other": .bool(true)])]))]).actions == ["conflict"],
    !matches(stored(.real(1)), stored(.integer(1)), at: finder("viewOptionsVersion", .integer(1))),
    !matches(stored(.real(9007199254740992)), stored(.integer(9007199254740993)), at: size)
  else { throw Failure("Finder numeric comparison failed") }
  let a = Leaf(domain: "example.app", key: "bindings", path: ["a"], desired: .string("new"))
  let b = Leaf(domain: "example.app", key: "bindings", path: ["a"], desired: .string("old"))
  let old = Slot(present: true, value: .string("old"))
  let drift = Slot(present: true, value: .string("other"))
  guard plan([a], nil, [old]).actions == ["conflict"], plan([a], [b], [old]).actions == ["update"],
    plan([b], [b], [drift]).actions == ["preserve-drift"]
  else { throw Failure("planning self-test failed") }
  let root = Slot(present: true, value: .object(["a": .string("old"), "unrelated": .bool(true)]))
  let changed = try set(root, a.path[...], Slot(present: true, value: a.desired))
  guard try at(changed, ["unrelated"]) == Slot(present: true, value: .bool(true)) else {
    throw Failure("dictionary self-test failed")
  }
  let recovered = try set(changed, a.path[...], old)
  guard recovered == root else { throw Failure("synthetic rollback failed") }
  let absent = try set(Slot.missing, ["new", "leaf"][...], Slot(present: true, value: .integer(1)))
  guard try at(absent, ["new", "leaf"]) == Slot(present: true, value: .integer(1)) else {
    throw Failure("nested creation failed")
  }
  guard try set(absent, ["new", "leaf"][...], .missing, prune: [[], ["new"]]) == .missing else {
    throw Failure("created parent rollback failed")
  }
  let withSibling = try set(
    absent, ["new", "sibling"][...], Slot(present: true, value: .bool(true)))
  let preserved = try set(withSibling, ["new", "leaf"][...], .missing, prune: [[], ["new"]])
  guard try at(preserved, ["new", "sibling"]) == Slot(present: true, value: .bool(true)) else {
    throw Failure("new sibling rollback failed")
  }
  let backend = MemoryBackend()
  try backend.write(a, root)
  let memoryChange = Change(
    leaf: a, before: old, after: Slot(present: true, value: a.desired), absentParents: [])
  try execute([memoryChange], rollback: false, backend: backend)
  guard try at(backend.read(a), a.path) == memoryChange.after else {
    throw Failure("memory apply failed")
  }
  guard plan([a], [a], [memoryChange.after]).actions == ["unchanged"] else {
    throw Failure("repeated apply failed")
  }
  try execute([memoryChange], rollback: true, backend: backend)
  guard try backend.read(a) == root else { throw Failure("memory rollback failed") }
  // Recovery accepts a mixture of completed and not-yet-written leaves.
  try execute([memoryChange], rollback: true, backend: backend)
  try backend.write(a, set(root, a.path[...], drift))
  do {
    try execute([memoryChange], rollback: true, backend: backend)
    throw Failure("external drift accepted")
  } catch let e as Failure where e.description.contains("managed value changed") {}
  let receipt = Receipt(changes: [memoryChange], baselineBefore: [b], baselineAfter: [a])
  guard try JSONDecoder().decode(Receipt.self, from: data(receipt)).changes[0].before == old else {
    throw Failure("receipt self-test failed")
  }
  let raw = try JSONSerialization.jsonObject(with: Data("[false,true,0,1,1.5]".utf8)) as! [Any]
  guard
    try raw.map({ try Value.from($0) }) == [
      .bool(false), .bool(true), .integer(0), .integer(1), .real(1.5),
    ]
  else { throw Failure("strict scalar type self-test failed") }
  do {
    _ = try at(Slot(present: true, value: .string("wrong")), ["nested"])
    throw Failure("unexpected type accepted")
  } catch let e as Failure where e.description.contains("non-dictionary") {}
  var template = Array((NSTemporaryDirectory() + "workstation-defaults-test-XXXXXX").utf8CString)
  guard let dir = mkdtemp(&template) else { throw Failure("cannot create isolated test directory") }
  let path = String(cString: dir)
  defer { try? FileManager.default.removeItem(atPath: path) }
  // Foundation may present /private/var as /var. Resolve only the test
  // directory so normal state access continues to reject all symlinks.
  guard let canonical = realpath(path, nil) else { throw Failure("cannot resolve test path") }
  defer { free(canonical) }
  let testRoot = String(cString: canonical)
  let testHome = URL(fileURLWithPath: testRoot)
  let templates = testHome.appendingPathComponent(".config/setup/templates")
  try FileManager.default.createDirectory(at: templates, withIntermediateDirectories: true)
  let desiredFile = templates.appendingPathComponent("macos-defaults.json")
  try Data(#"{"example.app":{"bindings":{"a":"new","b":false}}}"#.utf8).write(to: desiredFile)
  let fixture = MemoryBackend()
  try fixture.write(a, root)
  let leaves = try loadDesired(desiredFile.path)
  let first = try plan(leaves, nil, current(leaves, fixture))
  guard first.actions == ["conflict", "create"] else { throw Failure("first review mismatch") }
  let accept = ["apply", "--accept-reviewed", try digest(first)]
  func test(_ args: [String]) throws {
    try reconcile(args, home: testRoot, backend: fixture)
  }
  for args in [["apply"], ["apply", "--accept-reviewed", "stale"]] {
    do {
      try test(args)
      throw Failure("unreviewed change accepted")
    } catch is Conflict {}
  }
  guard try fixture.read(a) == root else { throw Failure("conflict modified state") }
  fixture.failAfter = 1
  do {
    try test(accept)
    throw Failure("interruption was not triggered")
  } catch let e as Failure where e.description == "test interruption" {}
  fixture.failAfter = nil
  try test(["rollback"])
  guard try fixture.read(a) == root else { throw Failure("interrupted rollback failed") }
  try test(accept)
  let applied = try fixture.read(a)
  try test(["apply"])
  guard try fixture.read(a) == applied else { throw Failure("repeat apply changed settings") }
  try fixture.write(a, set(applied, a.path[...], drift))
  do {
    try test(["rollback"])
    throw Failure("rollback erased a user change")
  } catch let e as Failure where e.description.contains("managed value changed") {}
  try fixture.write(a, applied)
  try test(["rollback"])
  guard try fixture.read(a) == root else { throw Failure("complete rollback failed") }
  // Both supported arrays use the same real transaction and private receipt path,
  // with all preference reads and writes confined to the memory backend.
  let finder = Leaf(
    domain: "com.apple.finder", key: "StandardViewSettings",
    path: ["ExtendedListViewSettingsV2", "columns"], desired: .array([]))
  let hotkey = Leaf(
    domain: "com.apple.symbolichotkeys", key: "AppleSymbolicHotKeys",
    path: ["42", "value", "parameters"], desired: .array([]))
  func column(_ id: String, _ width: Value, extra: [String: Value] = [:]) -> Value {
    var fields: [String: Value] = [
      "identifier": .string(id), "visible": .bool(true),
      "ascending": .bool(false), "width": width,
    ]
    fields.merge(extra) { _, new in new }
    return .object(fields)
  }
  let columnsBefore = Value.array([column("name", .real(120.5)), column("date", .integer(80))])
  let parametersBefore = Value.array([.integer(1), .integer(2), .integer(3)])
  let finderRoot = Slot(
    present: true,
    value: .object([
      "ExtendedListViewSettingsV2": .object([
        "columns": columnsBefore, "unrelated": .string("keep"),
      ]),
      "other": .bool(true),
    ]))
  let hotkeyRoot = Slot(
    present: true,
    value: .object([
      "42": .object(["value": .object(["parameters": parametersBefore, "sibling": .bool(true)])])
    ]))
  let arrayFixture = MemoryBackend()
  try arrayFixture.write(finder, finderRoot)
  try arrayFixture.write(hotkey, hotkeyRoot)
  let arrayInput =
    #"{"com.apple.finder":{"StandardViewSettings":{"ExtendedListViewSettingsV2":{"columns":[{"identifier":"date","visible":true,"ascending":false,"width":81},{"identifier":"name","visible":true,"ascending":false,"width":121}]}}},"com.apple.symbolichotkeys":{"AppleSymbolicHotKeys":{"42":{"value":{"parameters":[4,5,6]}}}}}"#
  try Data(arrayInput.utf8).write(to: desiredFile)
  let arrayLeaves = try loadDesired(desiredFile.path)
  let arrayPlan = try plan(arrayLeaves, nil, current(arrayLeaves, arrayFixture))
  guard arrayPlan.actions == ["conflict", "conflict"] else { throw Failure("array review failed") }
  try reconcile(
    ["apply", "--accept-reviewed", try digest(arrayPlan)], home: testRoot, backend: arrayFixture)
  let finderAfter = try arrayFixture.read(finder)
  let hotkeyAfter = try arrayFixture.read(hotkey)
  try reconcile(["apply"], home: testRoot, backend: arrayFixture)
  guard try arrayFixture.read(finder) == finderAfter, try arrayFixture.read(hotkey) == hotkeyAfter
  else {
    throw Failure("array repeat apply failed")
  }
  // An independent change inside the array is a managed-leaf conflict at rollback.
  let changedColumns = Value.array([
    column("date", .integer(81), extra: ["local": .bool(true)]), column("name", .integer(121)),
  ])
  try arrayFixture.write(
    finder, set(finderAfter, finder.path[...], Slot(present: true, value: changedColumns)))
  do {
    try reconcile(["rollback"], home: testRoot, backend: arrayFixture)
    throw Failure("array drift accepted")
  } catch let e as Failure where e.description.contains("managed value changed") {}
  try arrayFixture.write(finder, finderAfter)
  try reconcile(["rollback"], home: testRoot, backend: arrayFixture)
  guard try arrayFixture.read(finder) == finderRoot, try arrayFixture.read(hotkey) == hotkeyRoot
  else {
    throw Failure("array rollback lost order, width type, or sibling")
  }
  let localColumns = Value.array([
    column("name", .real(120.5), extra: ["local": .string("keep")]),
    column("date", .integer(80)), column("extra", .integer(90)),
  ])
  let localRoot = try set(finderRoot, finder.path[...], Slot(present: true, value: localColumns))
  try arrayFixture.write(finder, localRoot)
  let localPlan = try plan(arrayLeaves, nil, current(arrayLeaves, arrayFixture))
  do {
    try reconcile(
      ["apply", "--accept-reviewed", try digest(localPlan)], home: testRoot, backend: arrayFixture)
    throw Failure("lossy transaction accepted")
  } catch let e as Failure where e.description.contains("replacement would lose") {}
  guard try arrayFixture.read(finder) == localRoot, try arrayFixture.read(hotkey) == hotkeyRoot
  else {
    throw Failure("loss refusal modified preferences")
  }
  // Missing fields, wrong types, duplicates and unrelated array paths fail closed.
  let invalidColumns: [Value] = [
    .array([.object(["identifier": .string("name")])]),
    .array([column("name", .string("wide"))]),
    .array([column("name", .integer(1)), column("name", .integer(2))]),
  ]
  for invalid in invalidColumns {
    do {
      try validateArray(invalid, leaf: finder, desired: false)
      throw Failure("malformed columns accepted")
    } catch let e as Failure where e.description.contains("Finder column") {}
  }
  for invalid in [
    Value.array([.integer(1), .integer(2)]), .array([.integer(1), .bool(true), .integer(3)]),
  ] {
    do {
      try validateArray(invalid, leaf: hotkey, desired: false)
      throw Failure("malformed parameters accepted")
    } catch let e as Failure where e.description.contains("three integers") {}
  }
  do {
    try validateArray(.array([]), leaf: a, desired: true)
    throw Failure("unrelated array accepted")
  } catch let e as Failure where e.description.contains("only supported") {}
  let wantedFinder = arrayLeaves.first { $0.domain == finder.domain }!
  for live in [
    Value.array([column("name", .integer(1), extra: ["local": .bool(true)])]),
    .array([column("name", .integer(1)), column("local", .integer(2))]),
  ] {
    do {
      try checkArrayReplacement(wantedFinder, before: Slot(present: true, value: live))
      throw Failure("lossy Finder replacement accepted")
    } catch let e as Failure where e.description.contains("replacement would lose") {}
  }
  let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
  guard fd >= 0 else { throw Failure("cannot open test directory") }
  defer { close(fd) }
  try save(fd, "receipt.json", receipt)
  guard try readFile(fd, "receipt.json", Receipt.self)?.changes[0].after == memoryChange.after
  else { throw Failure("isolated receipt test failed") }
  guard symlinkat("receipt.json", fd, "link.json") == 0 else {
    throw Failure("cannot create test symlink")
  }
  do {
    _ = try readFile(fd, "link.json", Receipt.self)
    throw Failure("state symlink accepted")
  } catch let e as Failure where e.description == "cannot open private state" {}
}
do { try run() } catch {
  fputs("workstation-defaults: \(error)\n", stderr)
  exit(error is Conflict ? 1 : 3)
}
