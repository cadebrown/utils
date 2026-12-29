# Optional live continuity checks

These checks start disposable local servers and an interactive Zsh under a temporary home. Supply explicit executable paths; no existing multiplexer sessions or configuration are used. Run on a system with Python 3, a PTY, Zsh and the selected multiplexer installed:

```sh
python3 remote/tests/continuity.py rex --binary /absolute/path/to/rex --zsh /absolute/path/to/zsh
python3 remote/tests/continuity.py zellij --binary /absolute/path/to/zellij --zsh /absolute/path/to/zsh
```

Zellij attaches, detaches, reattaches and checks that the shell PID is unchanged. Rex checks the same shell PID through separate CLI connections; its CLI does not provide a terminal attach client, so this does not test GUI detach and reattach. Both tests remove their isolated session and server state. They do not exercise SSH, network reconnection, login shells, or persistence across a server restart. Run only with trusted binaries.
