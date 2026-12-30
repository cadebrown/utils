# macOS defaults

`darwin.nix` produces an attribute set for nix-darwin's `system.defaults`;
it does not write preferences or apply a configuration. Import it with no
arguments to retain the desktop profile's existing baseline. To select only a
single Finder preference:

```nix
system.defaults = import ./desktop/darwin.nix {
  sections = [ "finder-pathbar" ];
};
```

Select several sections by listing their names. An empty list returns `{}` and
an unknown name fails evaluation. Sections merge recursively in order; later
values win if sections overlap. Nix-darwin's normal module merge and override
rules still apply around the resulting value.

| Section | Intended settings and trade-off |
| --- | --- |
| `baseline` | Existing desktop defaults, including key repeat, text substitutions, dark appearance, window and Dock behavior, Finder, screenshots, clock, Activity Monitor, Spaces, and WindowManager. This is broad and opinionated. |
| `finder-pathbar` | Show the path bar; useful as a one-setting trial. Already included in `baseline`. |
| `finder-navigation` | New Finder windows open Home; column widths adjust to names. |
| `text` | Disable inline text prediction. Some users prefer predictions. |
| `windows` | Scrollbar-track clicks jump to the chosen position; disable automatic termination of inactive apps. The latter may increase resource use. |
| `animation` | Disable smooth scrolling and animated focus rings where honored. |
| `finder-hide-desktop` | Hide desktop icons without deleting files. This can make files less visible. |
| `finder-no-trash-warning` | Disable the confirmation before emptying Trash. This removes a safeguard and is separately opt-in. |
| `alt-tab-windows` | Instant, medium dark thumbnails of recently focused windows on the active display. Background capture keeps thumbnails fresh and can show the macOS recording indicator. |
| `screenshot-name` | Set the screenshot filename prefix to `Screenshot`. It does not choose a destination or create directories. |

The baseline already sets PNG screenshots, disables shadows and floating
thumbnails; it leaves the destination unspecified. It also disables the Finder
extension-change warning and macOS tiling, among other choices. Review the
actual values in `darwin.nix` before using it. The additional sections do not
include app-specific, account, security, backup, device-enrollment or
organization settings. Custom preferences may depend on the macOS release and
may be ignored by applications.

Before applying, inspect the resulting configuration and save the previous
values for the affected keys, including whether each key was absent. Use a
disposable account for a trial. Finder, Dock, or applications may need restarting,
and some settings may need logout. Removing a section from a configuration is
not a reliable undo of values already written: restore the recorded values or
remove previously absent keys using the appropriate macOS preference tools.
No live application or recovery was tested by this module's evaluation tests.
