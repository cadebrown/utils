import AppKit
import UniformTypeIdentifiers

// Launch Services can return before a user has answered the system dialog.
// Wait for AppKit's completion handler, then let the caller re-probe Finder.
let args = CommandLine.arguments
guard args.count == 4, args[1] == "set-handler",
  let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: args[2]),
  let type = UTType(args[3]), type.identifier != "public.html"
else {
  fputs("Unavailable app or unsupported document type\n", stderr)
  exit(2)
}
NSWorkspace.shared.setDefaultApplication(at: app, toOpen: type) { error in
  if let error {
    fputs("Default application change failed: \(error.localizedDescription)\n", stderr)
    exit(1)
  }
  exit(0)
}
RunLoop.main.run()
