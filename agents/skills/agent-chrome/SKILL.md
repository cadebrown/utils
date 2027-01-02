---
name: agent-chrome
description: Use the shared signed-in Chrome profile for agent browser work, including headless sessions, login walls, and the difference from isolated project tests.
---

# Use the shared agent Chrome

Signed-in browser work uses one persistent Chrome profile owned by `agent-chrome`. Chrome DevTools MCP and Playwright MCP already attach to that browser. Do not launch a second Chrome, copy the daily profile, or close the shared browser.

The first MCP server process starts Chrome if it is not already running. `status` and `check` do not.

## Choose the browser

| Need | Route |
| --- | --- |
| Signed-in pages, cookies, extensions, 1Password | Chrome DevTools MCP or Playwright MCP |
| Project UI tests, fixtures, screenshots of a local app | Isolated `playwright-cli` or the project's test runner |
| Native window, file sheet, or desktop app | `desktop-control` |

Playwright MCP uses the shared signed-in profile. Use `playwright-cli` for isolated project tests.

Use one browser tool at a time. The shared profile has one set of tabs. Pin the page you mean, and leave unrelated tabs alone.

Chrome DevTools MCP 1.17 requires `pageId` on page tools. Call `list_pages` first. If no page exists, call `new_page`, then pass that `pageId` to `click`, `fill`, `evaluate_script`, and the other page tools.

## Check the profile

```sh
agent-chrome status --json
agent-chrome check
```

`status` and `check` do not start Chrome or print cookies, passwords, or emails. `check` fails only when the profile is missing or another browser owns the DevTools port. Missing 1Password or Google sign-in is a warning.

If a signed-in page shows a login wall, run `agent-chrome check` and stop for a person to renew that session with `agent-chrome setup`. `setup` opens a visible window even if agent Chrome is already running. Headless sessions can reuse stored cookies. They cannot complete 1Password unlock or a visible sign-in.

## Headless and headed

With a graphical session, agent Chrome starts headed and without a startup window. Without a display, it starts `--headless=new` on the same profile. Force a mode with `AGENT_CHROME_HEADLESS=1` or `AGENT_CHROME_HEADLESS=0`. A later headed start restarts a leftover headless browser when a display is available.

`agent-chrome stop` asks the browser process to exit so cookies can flush. Do not kill Chrome helper processes yourself.

Project tests stay isolated even on a headless machine. Do not point `playwright-cli` at the shared profile unless the task explicitly needs that signed-in state.
