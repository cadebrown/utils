# Shared agent Chrome

`agent-chrome` keeps one persistent Chrome profile for signed-in agent work. Chrome DevTools MCP and Playwright MCP attach to that browser. Project tests keep using an isolated browser.

The profile is a separate user-data directory, not a copy of daily Chrome. Chrome refuses DevTools on its default profile directory, and a copied profile would also mix the person's live windows with agent work.

The DevTools port binds to `127.0.0.1`. Any local process can drive the signed-in agent browser while that port is up.

## Commands

```sh
agent-chrome setup          # open a visible window and print the one-time sign-in steps
agent-chrome check          # report missing setup without starting Chrome
agent-chrome status --json  # local process and profile facts only
agent-chrome stop
```

`status` and `check` do not start Chrome, sign in, or print cookies, passwords, or account emails. Starting an MCP server starts Chrome if it is not already running. Login and ordinary status commands do not.

MCP starts Chrome with `--no-startup-window`. `setup` opens a visible window. If Chrome is already running without a window, or headless, `setup` restarts it with a visible window. If no graphical session is available, MCP starts the same profile with `--headless=new`. A later headed start restarts a leftover headless browser when a display is available. Headless mode can reuse stored cookies. Setup, 1Password unlock, and a visible login wall still need a person at a display.

The workstation package starts the pinned `chrome-devtools-mcp` and `playwright-mcp` binaries. It does not fetch either tool with `npx` when a client connects.

Chrome DevTools MCP 1.17 requires `pageId` on page tools. Call `list_pages`, open a page with `new_page` if needed, then pass that `pageId`.

## What stays current

Installed extensions update through Chrome. 1Password fills from the desktop app after unlock. Cookies already stored in the agent profile survive a restart until the site expires them. `agent-chrome stop` asks the browser process to exit so Chrome can flush that state.

A login made later in daily Chrome does not appear here. When a session expires, `agent-chrome check` or the login wall is the signal to sign in again in the agent profile.

Several agent clients share this one browser. New DevTools pages open in the background so one session does not steal the visible tab from another. Use one browser tool at a time.

Playwright MCP uses this shared profile. Isolated project tests stay on `playwright-cli` or the project's test runner.

`check` fails when the profile is missing or another browser owns the port. Missing Google sign-in or 1Password is a warning, because some tasks only need site cookies.

## Overrides

| Variable | Default |
| --- | --- |
| `AGENT_CHROME_DIR` | `$XDG_STATE_HOME/agent-chrome` or `~/.local/state/agent-chrome` |
| `AGENT_CHROME_PORT` | `19222` |
| `AGENT_CHROME_BIN` | managed Chrome, then the platform Chrome executable |
| `AGENT_CHROME_HEADLESS` | headed when a graphical session exists, otherwise headless |
| `AGENT_CHROME_START_TIMEOUT` | `20` seconds |
| `AGENT_CHROME_STOP_TIMEOUT` | `8` seconds |
| `AGENT_CHROME_DEVTOOLS_MCP` | `chrome-devtools-mcp` on `PATH` |
| `AGENT_CHROME_PLAYWRIGHT_MCP` | `playwright-mcp` on `PATH` |

The Chrome user-data directory is `$AGENT_CHROME_DIR/profile`. Runtime files stay in `$AGENT_CHROME_DIR/run`. The command refuses Chrome's default user-data directory.

Agents should follow the `agent-chrome` skill for routing, then `browser-workflow` for the page interaction itself.
