# Optional macOS app updater preferences

`updates.nix` returns user preference domains for selected package names. It is
opt-in: importing it does not apply settings. For example:

```nix
(import ./updates.nix { packages = [ "linearmouse" "hammerspoon" ]; }).preferences
```

A consumer can merge the result into nix-darwin
`system.defaults.CustomUserPreferences`, taking care not to overwrite other
keys in the same domain. It sets Sparkle's `SUEnableAutomaticChecks` and
`SUAutomaticallyUpdate` to false. This stops the framework's scheduled checks
and automatic downloads/installations when the app honors Sparkle's preferences;
manual checks remain available. It does not disable unrelated security feeds,
OS, Gatekeeper, or App Store updates. The application may override the preference,
perform its own checks, or use another defaults domain. Preference writes do not
prove network silence or remove an update already downloaded. Keep Nix packages
current deliberately: turning off app update checks also removes update notices.

Sparkle documents [automatic checks and downloads](https://sparkle-project.org/documentation/customization/)
and its [user-defaults lookup](https://sparkle-project.org/documentation/api-reference/Classes/SPUUpdaterSettings.html).
Its maintainer describes the [user-defaults key and the limit on apps forcing checks](https://github.com/sparkle-project/Sparkle/discussions/2849).

The following app versions were inspected in their Nix store bundles. Each has a
Sparkle framework linked by the main executable and no `SUDefaultsDomain` in
its Info.plist. This is version-specific evidence, not a promise for later
releases; recheck the bundle, defaults domain and behavior when upgrading.

| Package | App version | Sparkle version | Bundle identifier |
| --- | --- | --- | --- |
| alt-tab-macos | 11.10.2 | framework reports build 1 | com.lwouis.alt-tab-macos |
| linearmouse | 0.13.0 | 2.0.2-156-g07c71beb | com.lujjjh.LinearMouse |
| qlmarkdown | 1.5.7 | 2.10.0 | org.sbarex.QLMarkdown |
| syntax-highlight | 2.1.32 | 2.9.1 | org.sbarex.SourceCodeSyntaxHighlight |
| thaw | 3.0.1 | 2.10.1 | com.stonerl.Thaw |
| hammerspoon | 1.1.1 | 2.6.4 | org.hammerspoon.Hammerspoon |
| rex-app | 1.0.2 | 2.10.1-1-gfda4edfa | com.superlogical.rex |

Rex 1.0.2 can restore scheduled updates from its own settings. In General,
open the information button for Automatic Updates. Turn off installation
first, then downloading, then select Manually. These choices correspond to
`RexAppUpdateAutomation = "notify"` and `RexAppUpdateCheckFrequency = "manual"`.
With the target Mac client already running and remote control enabled, use
`rex --autostart=false -C "$client_id" do client.update.status --json`.
Expect `automatic_checks` and `automatic_downloads` false and `automation` set
to `notify`. This reads status without requesting a release check.

The Rex controls and client status were checked on 1.0.2. Selecting by name does not
validate the actual installed version. Review the preferences after an upgrade;
a different build or distribution can use a different updater.

Stats uses its own [update schedule](managed-apps/stats.md). The `stats-refresh`
desktop section selects the string `Never`. Verify it in the running app.
Review login items separately. `LaunchAtLoginNext` controls a legacy migration.

Other inspected GUI packages outside this Sparkle module include obs-studio,
mpv-with-scripts, vlc-bin-arm64, kdenlive, gimp, omniwm, terminal-notifier,
google-chrome, raycast, stats, firefox-bin, source-in-code, 1password,
audacity, inkscape, blender, reaper and zotero. VLC includes Sparkle but its
main executable does not link it, so framework presence alone is insufficient.
Ghostty and the editors vscode, cursor, antigravity-ide and zed-editor have
separate configuration owners. Unsupported here means no confirmed preference
is emitted, not that the app lacks an updater. Independently managed signed
apps require their own distribution-specific investigation.

To undo, remove the selection and explicitly restore only the managed
keys according to the consumer's preference-management procedure. Simply
removing a declaration may leave previously written defaults behind. Restart
the app and verify its settings. Do not delete the whole preference domain.
