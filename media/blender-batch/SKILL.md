---
name: blender-batch
description: Inspect a saved .blend, run a repeatable bpy edit or render frames in a separate Blender process. For live viewport work use a session-aware integration instead.
---

# Work on a saved Blender scene

Find the project's Blender version and the intended input revision. Check `blender --version` or use the executable in the selected app bundle. If unavailable, report the missing prerequisite. An unsaved GUI edit is absent from a disk inventory.

For an inventory set `skill` to this skill directory and `scene` to the absolute input path. Choose a new report path.

```sh
blender --background --factory-startup --disable-autoexec "$scene" \
  --python-exit-code 1 --python "$skill/scripts/inventory.py" -- ./inventory.json
```

Check the filename, scene, camera, effective resolution, frame range and linked-library count. For a render, verify the referenced assets and fonts separately. Factory settings may omit project add-ons or custom engines. Auto-execution is disabled for embedded scripts and drivers. This does not sandbox a file or an explicitly invoked script. Isolate untrusted inputs.

For a repeatable edit, replace the inventory script with a reviewed project script using Blender's bundled `bpy`. Pass script arguments after `--`, save a new version and reopen it in another process. Preserve relative asset references when moving the file. Recheck the fields that should have changed.

For a preview, put render overrides **after** loading the file and the frame action last. Use a fresh directory, the saved camera and a frame in range.

```sh
mkdir ./preview && blender --background --factory-startup --disable-autoexec "$scene" \
  --render-output "$PWD/preview/frame-####" --render-format PNG --render-frame 1
```

Check the rendered image visually and verify dimensions. For animation sample motion at cuts and check playback. For an export, import the result into a fresh scene and check scale, materials and animation. A successful process exit alone cannot establish these properties.
