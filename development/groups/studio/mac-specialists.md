# macOS specialist tools

[Peekaboo](https://github.com/openclaw/Peekaboo) supplies a macOS automation app and CLI. The package pins the app and CLI artifacts from the same upstream release; the CLI archive is separate because the app bundle does not contain it. Peekaboo requires macOS 15 or newer. Its signed app includes Sparkle. Manage the version through Nix and verify that “Check for updates automatically” is off after adoption. macOS privacy permissions are granted by the user when needed.

[NVIDIA Nsight Systems](https://developer.nvidia.com/nsight-systems/get-started) is proprietary software governed by the EULA in its official disk image. The Apple Silicon macOS host can view reports and remotely profile supported Linux systems. Local macOS profiling uses Apple tools. The app and `nsys` CLI come from the same signed app bundle. Allow the unfree package `nvidia-nsight-systems-image` explicitly in the consumer's Nix policy.

Nix stages the upstream image at `share/nvidia-nsight-systems/image.dmg`. Its signed script resources use extended attributes that are lost if the app itself passes through the Nix store. Review the EULA in the image before use.

Run `setup-nsight-systems --check /Applications` to verify an existing app against the selected code signature and version. A different build can have the same display version. `nsys` verifies the signed application in `/Applications` before launching its CLI. `setup-nsight-systems --version` shows the exact selected release.

Run `setup-nsight-systems DIRECTORY` as a non-root user to copy the signed app into an existing directory. It refuses to overwrite an app, checks the pinned signature and version before and after copying, and preserves extended attributes. A failed copy can leave a partial destination. Inspect it before retrying. Updating the pin prepares the next disk image. Adopt a new version explicitly and retain the previous one until verified. Neither package grants permissions or changes app data.
