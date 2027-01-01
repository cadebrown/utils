---
name: desktop-control
description: Operate native apps, switch between windows, handle system dialogs or verify a desktop export using computer control. Use for visible app state and cross-app steps. For web page controls use browser-workflow.
---

# Keep each action bound to the right document

Use the application's supported object interface for repeatable changes and its visible controls for interactive state. Inspect the actual app, window, document name and current selection before editing. On a shared desktop, prefer a driver that targets a specific window. If focus is the only targeting mechanism, check it again before sending keys. A reachable command shell alone cannot establish access to a graphical session.

## Handle focus changes explicitly

- For keyboard problems, distinguish application activation, the key window and the control receiving text. A launcher or dropdown panel can take input while the previous app stays frontmost. A targeted typing action can change focus and invalidate the test. Use physical input in an empty, harmless field for the final check. Never inspect the text of a user's keystrokes.
- If real input is landing in the wrong app, pause desktop actions. Check for an active background control session before changing window rules. Keep native shortcuts with one owner. End only the approved session and verify input again. Never install a focus-forcing loop or an automatic process killer.

- Use the current accessibility tree or the client's supported visual controls. Reinspect after a modal opens, a menu closes, a window moves or another app takes focus. Ignore coordinates from an earlier screenshot after a layout change.
- For a handoff between browser and desktop, finish the web action first. Locate the file chooser or save sheet belonging to that window, then return to the originating tab and check the result. Avoid simultaneous drivers operating the same controls.
- Before confirming a dialog, read the destination, filename, selected format and potential overwrite. Preserve the source and unsaved edits. If the proposed target has changed or belongs to another task, stop that action and re-establish the intended target.
- If the system blocks observation or requires a human step, report the specific blocked action. Use the supported takeover mechanism when available. Never grant permissions, change system preferences or initiate a recording merely to diagnose access.

## Verify the user's artifact

Wait for the application to finish saving. Inspect the output independently, using a separate viewer or reopening a safe copy. Check the properties that a file's existence cannot establish, such as artboard count, page order, transparency or whether the source remains editable. Keep a record of open documents and any state the user must preserve. Leave unrelated windows and clipboard contents alone.

Example — Export just page 2 of an invented three-page booklet to a new PDF. Confirm the range in the export sheet. Open the resulting PDF and verify one page with the expected heading. If the app offers to replace an existing file, preserve it unless replacement was authorized. The completed dialog alone cannot settle what the PDF contains.

## Use an on-demand Linux display

If the task needs a separate GUI, check for `agent-desktop` on the target
and confirm the intended account. Run `agent-desktop status NAME` before
starting a new session. Launch a native Wayland application or a headed
Playwright test with `agent-desktop run NAME -- PROGRAM`. Verify the actual
target using `agent-desktop run NAME -- niri msg --json windows`.
A local computer-use client does not automatically follow a remote display.
Never substitute the owner's live desktop or unlock their login session.

Use `agent-desktop-view HOST NAME` to let the owner observe from macOS or
Linux. Request `--control` only when input is intended. The session has an
ephemeral home but shares the Unix account's privileges. Keep results in the
intended project and stop disposable sessions after verifying the output.
