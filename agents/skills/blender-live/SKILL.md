---
name: blender-live
description: Inspect and iteratively edit an authorized Blender scene with bpy and an existing bridge, or choose a controlled background run. Use blender-batch for offline inventories and unattended exports.
---

# Choose a Blender execution surface

Use Blender's own Python environment for `bpy`. Check the installed Blender version, file format, active scene, view layer, current mode, selection, frame, units and unsaved changes. An available CLI does not imply a running editor or connected bridge. Keep scripts under version control when they are meant to recreate assets.

1. **Interactive edit.** If the user needs the open scene, verify the selected editor session and the existing client bridge with an inspection such as `bpy.app.version_string`, `bpy.context.scene.name` and `len(bpy.context.scene.objects)`. If unavailable, offer a reproducible background script against a saved copy. Never start a remote evaluator or install an add-on to make a review possible.
2. **Offline edit.** For a trusted, disposable copy run `blender --background --factory-startup --disable-autoexec scene.blend --python-exit-code 1 --python build.py`. Review the script first. It runs with user access despite disabled automatic scripts. Set explicit inputs and output paths. See [Blender's argument order](https://docs.blender.org/manual/en/latest/advanced/command_line/arguments.html).
3. **Apply a small change.** Use the data API where possible. Name a new collection for generated objects, link it once, preserve other collections and choose a repeat-run policy. Before a context-sensitive operator, verify the active area, interaction mode and selected object. Restore the working view and frame after inspection.
4. **Verify.** Inspect counts, scale, transforms and dependency-graph results. Render an early low-resolution preview from the intended camera. Inspect silhouettes, clipping, missing textures and lighting, then reopen the new file independently. For animation, check start, motion, contacts and end frames. Include the exact script and report what stayed untested.

Use the specialist Blender skills for scene design, geometry nodes, materials, lighting, QA and export. Prefer a separate output over writing into the source. Keep unsaved edits intact.
