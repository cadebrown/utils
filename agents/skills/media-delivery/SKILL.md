---
name: media-delivery
description: Inspect and validate image, audio or video conversions, FFmpeg exports, color and timing issues. Use Blender workflows for creating a scene and diagrams-and-data for charts.
---

# Verify the delivered media

Record the requested destination, container, codec, display size, frame timing, audio layout, color tags, transparency and subtitles. Preserve the input. Inspect only authorized media. Keep nonessential metadata private. Export to a new path, keeping project files and original streams available for later edits.

- Inventory streams with `ffprobe -v error -show_entries stream=index,codec_type,codec_name,width,height,pix_fmt,color_space,color_transfer,avg_frame_rate,sample_rate,channels:format=duration -of json input.mov`. Check orientation and timestamps before treating stored width or a nominal frame rate as ground truth.
- For a trim, identify whether the user wants exact presentation boundaries or keyframe-aligned stream copying. Check cuts around the boundary. Preserve variable-rate timing unless a specific delivery target requires conversion.
- Map only intended tracks. Check supported formats with the selected build. Confirm the encoder can run on this device with a small sample. Decoder and encoder acceleration are separate. When preserving HDR or alpha, inspect actual decoded frames on a compatible viewer and verify tags again.
- Verify streams, duration and synchronization after export. For an ordinary playable A/V sample, decode to a null sink with `ffmpeg -nostdin -v error -xerror -i output.mp4 -map '0:v?' -map '0:a?' -f null -`. Inspect representative frames at the beginning, a transition and the end. Listen to the actual output when sound matters.

For example, a correct duration can still mask an audio lead. Compare a visible impact and its transient near both ends before changing timestamps. If decoding or playback is unavailable, state which check remains. [FFmpeg reference](https://ffmpeg.org/ffmpeg.html) and [ffprobe reference](https://ffmpeg.org/ffprobe.html).
