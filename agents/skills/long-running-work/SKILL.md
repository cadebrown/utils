---
name: long-running-work
description: Run, monitor or resume an extended build, experiment, conversion or investigation across interruptions. Use when repeated work or a lost process could affect the result. A status summary alone needs no background job.
---

# Recover the work after an interruption

Define the observable finish, the user's stop conditions and the evidence that distinguishes progress from a stall. Check whether the running job already exists. A chat can resume while its process has exited, and a remote process can survive a lost connection. Choose an existing job runner or a supported persistent session on the execution host when needed. Verify that it owns the job. Avoid promising survival across logout or shutdown without evidence.

## Leave a checkpoint that can be tested

Use the project's approved working record or return a compact checkpoint in the conversation. Keep private operational details out of shared sources. Record enough to distinguish this run from a previous one.

- Identify the host or execution context, workspace, input revision, parameters and destination.
- Pair the job handle with a start time and task identity. A process ID can be reused.
- Identify the last **verified** unit, any incomplete outputs, the next read-only observation and the success check.
- For investigations, record the sources inspected, the current hypothesis and the observation that would disprove it.

Update after meaningful state changes. Use completion events when available. Otherwise respect the requested check interval, spacing out unchanged observations when no cadence was specified. A quiet log warrants a different observation such as a queue state, output count or job-owned progress marker. Keep monitoring through the requested stop condition while the session permits. Do not create a scheduler, cancel jobs or change resource limits as an incidental recovery step.

## Resume by observing

For existing tmux work, identify the intended host and socket before inspecting `tmux list-sessions` and `tmux list-panes -a -F '#{session_name} #{window_index} #{pane_id} #{pane_pid} #{pane_dead}'`. A living shell can outlast the task. Compare the task's own process identity, output and exit receipt. Preserve unrelated sessions, avoid dumping scrollback and never type into a user's existing shell. If no server is present, check job state independently before creating another one.

Compare the checkpoint with live job identity, inputs and outputs. If the same job is running, reconnect. If access fails, report the access failure and leave job state unknown. If the job ended, inspect its exit record and validate its output before scheduling any retry. Resume only safe units on matching inputs. Reconcile external effects before repeating a request with an uncertain result.

For a 12-part export with 12 files present, check the expected names, open each part and compare its record count with the source manifest. If part 8 is truncated and the other 11 match, regenerate part 8 separately when supported and authorized. Verify the assembled export with its intended reader. Report which units were reused, repaired or left unresolved.
