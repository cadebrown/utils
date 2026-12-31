---
name: interactive-systems
description: Build and validate an original interactive simulation, game mechanic or WebGPU renderer. Use for input latency, physics, frame pacing and graphics behavior. Skip static charts and ordinary web forms.
---

# Connect input, simulation and presentation

Identify the device, supported controls, coordinate systems, units, time step and target display sizes. Use original or authorized assets and preserve their attribution. Isolate one playable interaction with clear success, failure and reset behavior before expanding the scene.

- Keep simulation time separate from presentation time. Record inputs at simulation ticks for a repeatable test. Bound catch-up after a suspended tab. Interpolate between resolved states for rendering. Test at low and high frame rates and with a paused or disconnected input source.
- Check contact response, tunneling and motion limits with a small fixture. For example, an object moving farther than the wall thickness in one tick needs a swept test or smaller integration steps. Check both impact and near-miss trajectories. Re-run with half the time step.
- For WebGPU, identify the available adapter, device limits and required features before creating pipelines. Check shader compilation, validation messages, texture format, coordinate conventions, buffer layout and resource lifetime. Handle missing adapters, resizing and device loss visibly. Keep a fallback only if it preserves the intended experience.
- Verify keyboard focus, pointer capture, touch behavior, contrast, reduced-motion preferences and recovery after focus changes. Measure input delay, CPU time and GPU time separately. A single frame cannot establish pacing.

Deliver the runnable scene, a deterministic replay or reproduction steps and representative captures. Report unsupported hardware or missing inputs. Do not claim real-time behavior from a pre-rendered preview.
