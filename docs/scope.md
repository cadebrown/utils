# What belongs here

A useful setup should answer three questions. What will this change on my machine? Why would I want it? How do I undo it?

This project starts with those questions. It is a handbook and a place to develop reusable behavior in public. It currently contains no installer. The keyboard and status examples are design exercises.

## Share the useful defaults

A shortcut guide is much more useful when it includes the actual bindings and explains what they do. A package profile should name its tools and explain why each is present. A status command should explain exactly what its version and age mean. Publish those choices and show how to adapt them.

| Public here | Supplied by a consumer | Kept outside Git |
| --- | --- | --- |
| A full terminal profile with an example keymap | Which hosts select it and any local exceptions | Terminal history, sessions and clipboard data |
| A Linux workstation module and a sample VM | Physical disks, boot choices, users and allowed identities | Login credentials and recovery keys |
| A tool that compares selected preferences | The desired values for a particular machine | App sessions, caches and databases |
| A status renderer and the releases tested | Opt-in host summaries, local verification history | Live receipts and raw logs |
| An inventory schema and redacted example | Ownership, warranties and repair history | Original invoices and private documents |
| A skill for reviewing a change | Project-specific rules and approved integrations | Private transcripts, tokens and service responses |

The public path must work without anyone else's account or private files. Private extensions should be explicit. An example is always a demonstration, never a default deployment target.

## Build one piece at a time

Start with a task someone performs. Decide how it should behave across supported platforms. Compare a native feature, an existing tool and a custom implementation. Add code only when its benefit justifies ownership. Document the chosen trade-off, a way to verify it, and the condition that would change the decision.

For Linux, the intended direction is one NixOS baseline with opt-in capabilities and explicit host facts. For macOS, evaluate nix-darwin and Home Manager where they preserve native behavior. A hardware quirk, vendor application or account requirement needs its own justification. Sharing an operating environment does not require identical hardware, privileges or boot policies.
