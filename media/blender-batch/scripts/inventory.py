"""Run inside Blender after loading a scene. Write a new local JSON report."""

from collections import Counter
import json
from pathlib import Path
import sys

import bpy


def describe(scene):
    render = scene.render
    return {
        "name": scene.name,
        "camera": scene.camera.name if scene.camera else None,
        "objects_by_type": dict(Counter(obj.type for obj in scene.objects)),
        "frame_range": [scene.frame_start, scene.frame_end],
        "fps": render.fps / render.fps_base,
        "engine": render.engine,
        "resolution": [render.resolution_x, render.resolution_y],
        "resolution_percentage": render.resolution_percentage,
    }


if not bpy.data.filepath:
    raise RuntimeError("Open a saved .blend before running inventory.py")
output, = sys.argv[sys.argv.index("--") + 1:]
report = {
    "schema_version": 1,
    "blender_version": bpy.app.version_string,
    "file": Path(bpy.data.filepath).name,
    "active_scene": bpy.context.scene.name,
    "scenes": [describe(scene) for scene in bpy.data.scenes],
    "linked_libraries": len(bpy.data.libraries),
    "materials": len(bpy.data.materials),
}
with Path(output).open("x", encoding="utf-8") as stream:
    json.dump(report, stream, indent=2, sort_keys=True)
    stream.write("\n")
