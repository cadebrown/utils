# Document handlers

```sh
setup openers diff --json
setup openers apply
setup openers rollback
```

Run diff first. Each result names a suffix, detected type, previous app, proposed app and shared suffixes in the sample. Status `ready` means the association can be evaluated for adoption. An existing correct choice causes no write. A change to a type can affect files outside the sample. The default editors are `com.microsoft.VSCode` and `code.desktop`. Pass `--editor` to select a different installed editor. If a change cannot be verified, keep the receipt and roll back before retrying. The receipt is local under the XDG state directory in `setup/openers`. Use `--state-dir` for a separate review.

## macOS

The probe uses Swift and AppKit to inspect invented files, including the exact application Launch Services returns for a URL. It never opens the sample. It skips types with no recoverable previous handler, shared types whose samples disagree and broad or unsafe classes. HTML stays with the browser because macOS can ask to change the default web browser for that type. For other eligible types the command waits for AppKit to finish any confirmation dialog, then checks the result against the sample files. A declined change stops the batch and retains the receipt. Rollback restores the previous effective application, leaving later manual changes intact. Separate historical roles and inherited defaults cannot be reconstructed exactly. Save any role-specific overrides separately.

TypeScript has priority for `.ts` when the transport type lists just that suffix. An actual transport stream with that name needs Open With. A broader registration stays with its existing handler. The helper checks the type's published tags without opening user content.

The supplementary **Source in Code** app uses [imported type declarations](https://developer.apple.com/documentation/uniformtypeidentifiers/defining-file-and-data-types-for-your-app) for [specific development formats](text-types.json). Finder can offer it as an alternate for an otherwise unhandled document once Launch Services discovers the app. It checks a small prefix before sending regular UTF-8 text to the installed editor. Opening the helper cannot run a script, acquire trust for a folder, or change the default editor. Native bundles, links, executable files and non-text samples are declined. Remove the helper with the package profile. Use a real project file and inspect the Open With menu after registration.

## Linux

The adapter uses `xdg-mime` with an installed desktop entry and [shared MIME data](https://specifications.freedesktop.org/mime-apps-spec/latest/default.html). It preserves fallback applications and unrelated groups. An exact copy of the previous `mimeapps.list` is retained locally. A manual edit anywhere in that file blocks automatic rollback. If this happens, compare the receipt locally, preserve the intervening changes and reconcile before trying again. Desktop-specific overrides can take precedence over the generic file, so the adapter checks the effective results.

The additional MIME package declares low-priority patterns for programming formats. A high-priority `*.ts` pattern narrows the TypeScript override to this suffix and leaves general video types alone. Opening a video named `clip.ts` still needs an explicit player. Test an authentic sample through the file manager after profile adoption.
