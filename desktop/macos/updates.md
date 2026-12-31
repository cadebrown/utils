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
| thaw | 3.0.2 | 2.11.0 | com.stonerl.Thaw |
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

[Peekaboo 4.11.1](https://github.com/openclaw/Peekaboo/blob/v4.11.1/Apps/Mac/Peekaboo/Core/Updater.swift#L244-L257)
reads `autoUpdateEnabled` when it configures Sparkle. The default is true.
The profile sets it to false alongside both Sparkle preferences. Keep the
Mac app and CLI on the same pin. Do not open either to inspect a version.

[OBS Studio 33.1.0](https://github.com/obsproject/obs-studio/blob/33.1.0/frontend/widgets/OBSBasic_Updater.cpp#L174-L185)
checks its own `[General] EnableAutoUpdates` before contacting the Mac update
service. On macOS the profile stages `obs-updates.ini` for the
[application file](https://github.com/obsproject/obs-studio/blob/33.1.0/frontend/OBSApp.cpp#L564-L579)
`~/Library/Application Support/obs-studio/global.ini` in addition to the
Sparkle preferences. Use an explicit selection with OBS closed.

```sh
setup settings diff --app obs
setup settings apply --app obs
setup settings audit --app obs
```

The adapter can insert a missing `EnableAutoUpdates=false` on a clean
machine. An existing true value conflicts on first adoption. Review the
setting in OBS, turn off automatic checks if appropriate and quit normally
before retrying. Later manual changes stay local. The audit covers only
this field. It rejects duplicate keys or ambiguous sections, preserves
comments and unrelated sections, and leaves `user.ini` alone. Recheck
after the next app launch. As with other file settings, the local rollback
receipt contains a private copy of each changed file. Do not commit it.
`setup settings rollback` restores the most recent settings operation only
when its files have not changed.

On Apple silicon, the [Thaw package](managed-apps/thaw.nix) replaces only
the 3.0.1 pin with [3.0.2, build 136](https://github.com/thaw-app/Thaw/releases/tag/3.0.2).
It retains the macOS 27 minimum. The [release ZIP](https://api.github.com/repos/thaw-app/Thaw/releases/tags/3.0.2)
has SHA-256 `86f50c6de9066435503698305d71178efbb880d3cd053803a7cf181d4df8e350`.
Run `bash desktop/macos/managed-apps/test-thaw.sh "$result/Applications/Thaw.app"`
on the Nix output to check the bundle metadata, Developer ID and nested
signatures. Quit Thaw before replacing the copied app, including when the
only differences are permissions on framework links.

[Thaw 3.0.2 onboarding](https://github.com/thaw-app/Thaw/blob/3.0.2/Thaw/App/AppState.swift#L352-L356)
can reset both Sparkle choices. Decline automatic updates in onboarding,
then check the two preferences after a normal quit and reopen. Review drift
before accepting any new values. Leave consent to the user.

Other inspected GUI packages outside this Sparkle module include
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

## Update ownership by channel

Apply this rule to each new application. Select one owner for its executable and CLI, record the expected release and verify the installed identity. Turn off the supported self-updater, then test the setting after relaunch and at the next inventory review. When a control requires device management or cannot be verified, report that exception explicitly. Keep OS security updates, browser security components, certificate lists, malware blocklists and provider consent intact. A managed pin requires a prompt replacement process for security updates.

Run `workstation-app-origins --all` before upgrades. Use `workstation-permissions --verify --app firefox` or the relevant app key to compare the current copy with the profile and inspect its update checklist. Save private app data separately. Check active projects, licenses and open sessions before replacing a bundle. Upgrade one identity at a time, retain the earlier known-good package and compare the running copy after relaunch. Stop for review when the installed version is newer than the selected release.

### Firefox

The optional `systemPreferences` output targets the machine-wide Mozilla domain and stays separate from ordinary user defaults.

```nix
system.defaults.CustomSystemPreferences = (import ./desktop/macos/updates.nix {
  packages = [ "firefox-bin" ];
}).systemPreferences;
```

Review existing system policies before adoption. The [Mozilla Mac policy switch](https://support.mozilla.org/en-US/kb/managing-policies-macos-desktops) enables policy processing, which can also expose existing policies. The narrow [ManualAppUpdateOnly](https://firefox-admin-docs.mozilla.org/reference/policies/manualappupdateonly/) setting keeps explicit update checks available. After reopening Firefox verify the active policy in `about:policies`. Avoid installing a second release through About. Refresh the package pin promptly when Mozilla releases a security fix. To reverse the policy, remove the selection and restore the previous values for these two system keys, including their original presence or absence. Preserve unrelated policies.

### Management-only controls

`managedPayloads` returns reviewable data for an eligible device management service. Neither Home Manager nor nix-darwin applies these fragments. Inspect the desired scope before merging them with an existing managed profile. Never silently enroll a device to disable an updater.

```sh
nix eval --offline --json --expr '(import ./desktop/macos/updates.nix {
  packages = [ "google-chrome" "google-drive" "raycast" "claude-desktop" ];
}).managedPayloads'
```

| App | Policy and acceptance check |
| --- | --- |
| [Raycast](https://manual.raycast.com/enterprise/mdm-deployment) | Managed `com.raycast.macos` → `DisableAutomaticUpdates = true`. Confirm the update command disappears. Check Raycast Store extensions separately. |
| [Claude Desktop](https://support.claude.com/en/articles/12622667-enterprise-configuration-for-claude-desktop) | On eligible managed deployments, set `disableAutoUpdates = true` under `com.anthropic.claudefordesktop`. Verify policy delivery and observed app version. Claude Code uses its own preferences. |
| [Chrome and Google Drive](https://support.google.com/chrome/a/answer/7591084) | `com.google.Keystone` → `updatePolicies` → the selected app ID → `UpdateDefault = 2`. This requests manual updates only for the selected apps. Check [device eligibility](https://chromium.googlesource.com/chromium/src/+/main/docs/updater/functional_spec.md) and effective updater policy before relying on it. Leave global policy untouched. |

### Other owners and exceptions

- **ChatGPT and Codex.** [OpenAI's requirements reference](https://learn.chatgpt.com/docs/config-file/config-reference) documents `features.in_app_updates = false` in the system `requirements.toml`. Verify that requirement separately from the CLI prompt, desktop installer, optional plugins and the signed Computer Use helpers. Explicitly check client behavior when lower-level Sparkle values disagree.
- **Editors.** [VS Code](https://code.visualstudio.com/docs/supporting/faq) uses `update.mode = "none"` and `extensions.autoUpdate = "off"`. Review `extensions.autoCheckUpdates`, each installed profile and Settings Sync exclusions. Cursor and Antigravity use their own selected templates and extension stores. Inspect `setup settings audit --app antigravity` separately. Verify Zed’s `auto_update` switch and extensions independently. A selected version in `setup extensions diff` does not establish enablement.
- **App-specific controls.** Check Stats’ native update interval, OmniWM’s Luau update setting and Ghostty’s config. Verify the [1Password managed package](https://support.1password.com/deploy-1password/) and review updates at least monthly. Keep extension channels separately maintained. Check Tailscale's installed system extension and connectivity after a network handoff.
- **Bootstrap and project releases.** Record Steam’s actual client version after bootstrap. Keep Unity Editor and Hub on separate pins. Keep a single approved active version of each product. Archive superseded releases away from app search paths after checking the replacement, project compatibility and recovery copy. Preserve projects, plug-ins and licenses independently. For the rest, the [app inventory](permissions/manifest.json) distinguishes direct controls, packaged helpers, vendor channels and unverified opt-outs. No generic network block, destructive file permission change or undocumented preference is used as evidence of enforcement.
