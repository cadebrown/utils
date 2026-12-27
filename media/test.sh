#!/bin/sh
# Exercise a real render and a read-only scene inspection without opening the UI.
set -eu
here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
export HOME="$work"
blender=${BLENDER_BIN:-blender}
"$blender" --background --factory-startup --disable-autoexec --python-exit-code 1 \
  --python-expr 'import bpy, os
s = bpy.context.scene
s.render.resolution_x = s.render.resolution_y = 64
s.render.resolution_percentage = 100
s.render.engine = "CYCLES"
s.cycles.samples = 1
s.cycles.use_denoising = False
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath("sample scene.blend"))'
inspect() {
  "$blender" --background --factory-startup --disable-autoexec "$work/sample scene.blend" \
    --python-exit-code 1 --python "$here/blender-batch/scripts/inventory.py" -- "$1"
}
before=$(cksum "sample scene.blend")
inspect "scene report.json"
if inspect "scene report.json" >collision.log 2>&1; then
  echo 'Overwrote a previous inventory' >&2
  exit 1
fi
grep -q FileExistsError collision.log
python3 - <<'PY'
import json
with open("scene report.json", encoding="utf-8") as stream:
    report = json.load(stream)
assert report["schema_version"] == 1 and report["file"] == "sample scene.blend"
scene, = report["scenes"]
assert scene["objects_by_type"]["MESH"] == 1 and scene["camera"]
assert scene["resolution"] == [64, 64] and scene["engine"] == "CYCLES"
PY
"$blender" --background --factory-startup --disable-autoexec "$work/sample scene.blend" \
  --render-output "$work/frame-####" --render-format PNG --render-frame 1
test "$before" = "$(cksum "sample scene.blend")"
ffmpeg -v error -nostdin -n -loop 1 -i frame-0001.png \
  -f lavfi -i anullsrc=r=48000:cl=stereo -t 0.4 -r 10 -c:v ffv1 -c:a flac sample.mkv
test "$(ffprobe -v error -select_streams v:0 -count_frames \
  -show_entries stream=width,height,nb_read_frames -of csv=p=0 sample.mkv)" = "64,64,4"
ffmpeg -v error -nostdin -n -i sample.mkv -t 10 -map 0:v:0 -map '0:a:0?' \
  -c:v libx264 -crf 18 -pix_fmt yuv420p -c:a aac -movflags +faststart review.mp4
test "$(ffprobe -v error -select_streams a:0 \
  -show_entries stream=codec_name,sample_rate,channels -of csv=p=0 review.mp4)" = "aac,48000,2"
test "$(ffprobe -v error -select_streams v:0 -count_frames \
  -show_entries stream=codec_name,nb_read_frames -of csv=p=0 review.mp4)" = "h264,4"
echo "Blender inventory, overwrite protection, render and FFmpeg round trip passed"
