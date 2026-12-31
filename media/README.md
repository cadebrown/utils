# Media and documents

Use `import ./media { inherit pkgs; }` for the package list and managed skill files. Set `withEditors = false;` for a command-line workstation. The Blender skill also works with a separately installed Blender. Select one owner for each application to avoid opening a different version from Finder or the terminal.

On Apple silicon, Nix installs the official Blender app and runs `bin/blender` through a wrapper that starts the same bundle. Its own Python modules, signed libraries and Metal resources travel together. Linux keeps the Blender package from nixpkgs. To update the Mac pin, verify the arm64 disk image against the [release checksums](https://mirrors.dotsrc.org/blender/release/Blender5.3/blender-5.3.1.sha256), update the version and hash together, then verify the installed bundle with `codesign --verify --deep --strict` and run the media test below.

## Recording and audio editor versions

The creative group selects [OBS Studio 33.1.0](https://github.com/obsproject/obs-studio/releases/tag/33.1.0) and the media group selects [Audacity 4.0.2](https://github.com/audacity/audacity/releases/tag/Audacity-4.0.2). Apple silicon uses the [signed vendor images](../development/groups/studio/signed-media.md). On x86-64 Linux, [the source overrides](../development/groups/studio/linux-media.nix) keep Nixpkgs’ compiler and codec choices. Each override drops out when the pinned channel reaches that version or a newer one. Other platforms keep their channel packages.

Both Linux builds use the same [MIT-licensed Steinberg VST3 SDK](https://github.com/steinbergmedia/vst3sdk/blob/v3.8.0_build_66/LICENSE.txt). Audacity uses the system LV2 libraries. After an upgrade, check the OBS plugin directory and test a disposable recording and an Audacity project on a copy before opening saved work. Confirm device permissions and plugin compatibility separately. Restore the previous generation if either workflow regresses.

For local inference alongside media tools, the optional `localML` group uses [MLX Metal wheels selected for the target Mac](../development/groups/studio/mlx.md). Its Python environment and model files stay separate from Blender’s bundled interpreter.

## Pick the working format

| Job | Starting point | What to keep |
| --- | --- | --- |
| Inspect or convert audio and video | [FFmpeg and FFprobe](https://ffmpeg.org/documentation.html), MediaInfo, MKVToolNix, SoX and FLAC | Original streams, timing, color metadata and command |
| Timeline editing | [Kdenlive](https://kdenlive.org/download/) on Linux through Nix or the upstream macOS app | Project, original media, fonts and proxies that cannot be regenerated |
| Audio | [Audacity](https://www.audacityteam.org/) for waveform edits, [REAPER](https://www.reaper.fm/download.php) for multitrack mixing and automation | Editable session, source clips and plugin versions |
| Pattern-based production | [FL Studio](https://www.image-line.com/fl-studio/download) from Image-Line on macOS or Windows | Project and samples. Verify the edition can reopen saved work |
| Images | Inkscape, ImageMagick, ExifTool, resvg, WebP and HEIF tools. Linux adds Krita and GIMP | Layered master, color profile and a flattened proof |
| 3D and compositing | Blender on Apple silicon and supported Linux targets | Scene, linked assets, scripts, representative render and separately checked exports |

Kdenlive is the default video recommendation because a local timeline, proxies and frame-accurate cuts work across both desktop platforms. Use Blender when the work centers on animated scenes or compositing. `withReaper = true;` needs a consumer that permits the unfree `reaper` package. Vendor licenses, FL Studio installation, device permissions and plugins remain user-managed. This module never signs in or purchases anything.

The profile selects `ffmpeg-full`. Codec and hardware capabilities depend on the build and device. Inspect `ffmpeg -encoders`, `ffmpeg -filters` and `ffmpeg -hwaccels`, then encode a sample with the requested settings. For a short SDR review copy with one video track and optional audio use a fresh destination.

```sh
ffprobe -v error -show_streams -show_format -of json source.mov
ffmpeg -nostdin -n -i source.mov -t 10 -map 0:v:0 -map '0:a:0?' \
  -c:v libx264 -crf 18 -pix_fmt yuv420p -c:a aac -movflags +faststart review.mp4
ffprobe -v error -show_streams -show_format -of json review.mp4
```

Check playback, synchronization and color in the intended player. This example drops subtitles and extra tracks. HDR needs a separate color decision.

## Control Blender

Use a fresh [background process](https://docs.blender.org/manual/en/latest/advanced/command_line/arguments.html) with [Blender's Python API](https://docs.blender.org/api/current/info_tips_and_tricks.html) for repeatable work. See [blender-batch](blender-batch/SKILL.md) for commands and a versioned inventory of a saved scene. Point `skill` at this checkout's `media/blender-batch` or the installed `~/.agents/skills/blender-batch`. A separate system Python package is unnecessary.

For live interaction, [Blender Lab's MCP integration](https://www.blender.org/lab/mcp-server/) supports Blender 5.1 and newer. The [official project](https://projects.blender.org/lab/blender_mcp) describes a separate add-on and an MCP server launched by a compatible client. It can execute arbitrary Python and the project recommends isolation. Use a disposable environment without sensitive files, check the active file and unsaved edits, and stop the connection when finished. This module installs neither the add-on nor the server.

## Documents and scans

Use Pandoc to change document formats, Typst for native typesetting, or Tectonic for TeX. Tectonic may fetch support files on first use. Choose `withTeXLive = true;` for the much larger full TeX Live collection with traditional engines. Keep a project's selected engine and bibliography tool.

Inspect the file with `pdfinfo` and `pdftotext` before OCR. In an empty workspace with the input copied to `scan.pdf`, use [OCRmyPDF](https://ocrmypdf.readthedocs.io/en/latest/cookbook.html) to add a searchable layer to image pages. Check language availability with `tesseract --list-langs`. Preserve signed originals because rewriting can invalidate signatures.

```sh
ocrmypdf --skip-text -l eng scan.pdf searchable.pdf
qpdf --check searchable.pdf
pdftotext -layout searchable.pdf -
pdftoppm -f 1 -singlefile -png -scale-to 1200 searchable.pdf proof
```

Compare page counts, orientation and a sample of extracted names and numbers with the scan.

## Standalone checks

Use `nix eval --offline --impure --json --file media/test-pins.nix` from the checkout root with the locked input cached. This checks the Mac and Linux release selections, the editor opt-out, the Linux time-stretching dependency and the MLX wheel matrix. It does not build or launch any applications.

From the checkout root, run `sh media/test.sh` with Blender, Python 3, FFmpeg and FFprobe. Set `BLENDER_BIN` if needed. It creates a sample scene, rejects inventory overwrite, renders through Cycles, checks input preservation and verifies a four-frame H.264 review copy with a silent stereo AAC track. Run `sh media/test-documents.sh` with Typst, Ghostscript and Tesseract's English model for PDF-to-text verification. Both work in disposable directories. Neither exercises a GUI, live MCP nor GPU acceleration.
