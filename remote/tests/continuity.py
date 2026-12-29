#!/usr/bin/env python3
"""Optional live checks; all multiplexer state lives in a temporary directory."""
import argparse
import fcntl
import json
import os
from pathlib import Path
import pty
import select
import stat
import struct
import subprocess
import tempfile
import termios
import time


def wait_for(condition, timeout=10):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        value = condition()
        if value:
            return value
        time.sleep(0.05)
    raise AssertionError('timed out waiting for expected state')


def stop(proc):
    if proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()


def run(args, env, home, check=True):
    return subprocess.run(args, env=env, cwd=home, text=True, capture_output=True,
                          timeout=10, check=check)


def marker(path):
    return path.read_text().strip() if path.exists() else ''


def rex_test(binary, zsh, home, env):
    socket = home / 'runtime' / 'rex.sock'
    config = home / 'test.lua'
    config.write_text('-- isolated test configuration\n')
    env.update(REX_RUNTIME_DIR=str(socket.parent), REX_AUTOSTART='0', REX_CONFIG=str(config))
    server = subprocess.Popen([binary, 'server', 'run', '--listen', str(socket),
                               '--state-dir', str(home / 'state'), '--restore=false',
                               '--no-fs', '--socket-mode', '0600', '--config', str(config)],
                              env=env, cwd=home, stdin=subprocess.DEVNULL,
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    def rex(*args, check=True):
        return run([binary, '--autostart=false', '-S', str(socket), *args], env, home, check)
    try:
        wait_for(lambda: socket.is_socket() or (server.poll() is not None and 'exited'))
        assert socket.is_socket(), 'server exited before socket creation'
        assert stat.S_IMODE(socket.stat().st_mode) == 0o600
        rex('new', 'continuity', '--cwd', str(home), '--shell=none', '--', zsh, '-f', '-i')
        values = []
        for index in range(2):
            target = home / f'round{index}'
            rex('send', '-s', 'continuity', f'echo $$ > "$HOME/round{index}"')
            rex('send-key', '-s', 'continuity', 'enter')
            values.append(wait_for(lambda: marker(target)))
        assert values[0].isdigit() and values[0] == values[1], values
        print('Rex: same interactive Zsh PID across independent CLI connections')
    finally:
        try:
            if socket.is_socket():
                rex('kill', 'continuity', check=False)
        finally:
            stop(server)


def zellij_test(binary, zsh, home, env):
    config = home / 'config' / 'zellij'
    config.mkdir()
    (config / 'config.kdl').write_text(
        f'default_shell {json.dumps(zsh)}\n'
        'default_mode "locked"\nsession_serialization false\n'
        'show_setup_screen false\nshow_startup_tips false\nshow_release_notes false\n')
    env['ZELLIJ_CONFIG_FILE'] = str(config / 'config.kdl')
    # ZDOTDIR avoids reading the invoking user's interactive startup files.
    (home / '.zshrc').write_text('')
    name = 'continuity'
    processes = []
    try:
        values = []
        for index in range(2):
            master, slave = pty.openpty()
            fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack('HHHH', 34, 120, 0, 0))
            proc = subprocess.Popen([binary, 'attach', '--create', name], env=env, cwd=home,
                                    stdin=slave, stdout=slave, stderr=slave, start_new_session=True)
            os.close(slave)
            processes.append(proc)
            trace = bytearray()
            def poll():
                if select.select([master], [], [], 0.05)[0]:
                    try:
                        data = os.read(master, 65536)
                    except OSError:
                        data = b''
                    trace.extend(data)
                    if b'\x1b[6n' in data:
                        os.write(master, b'\x1b[1;1R')
                if proc.poll() is not None:
                    raise AssertionError(f'client exited early: {proc.returncode}: {trace[-2000:]!r}')
                return len(trace) > 500
            try:
                wait_for(poll)
                time.sleep(0.5)
                os.write(master, f'echo $$ > "$HOME/round{index}"\r'.encode())
                target = home / f'round{index}'
                def ready():
                    poll()
                    return marker(target)
                values.append(wait_for(ready))
                for key in (b'\x07', b'\x0f', b'd'):
                    os.write(master, key)
                    time.sleep(0.2)
                    if proc.poll() is None:
                        poll()
                def detached():
                    if proc.poll() is not None:
                        return True
                    poll()
                    return proc.poll() is not None
                wait_for(detached)
                assert proc.returncode == 0, proc.returncode
                sessions = run([binary, 'list-sessions', '--short'], env, home).stdout.splitlines()
                assert name in sessions, sessions
            finally:
                os.close(master)
        assert values[0].isdigit() and values[0] == values[1], values
        print('Zellij: same interactive Zsh PID after detach and reattach')
    finally:
        try:
            run([binary, 'kill-session', name], env, home, check=False)
        finally:
            for proc in processes:
                stop(proc)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('backend', choices=('rex', 'zellij'))
    parser.add_argument('--binary', required=True, help='absolute path to the multiplexer')
    parser.add_argument('--zsh', required=True, help='absolute path to Zsh')
    args = parser.parse_args()
    for value in (args.binary, args.zsh):
        if not Path(value).is_absolute() or not os.access(value, os.X_OK):
            parser.error(f'expected an absolute executable path: {value}')
    # Unix socket path limits are small; macOS's default temporary path can be long.
    short_tmp = '/tmp' if Path('/tmp').is_dir() else None
    with tempfile.TemporaryDirectory(prefix='mux-', dir=short_tmp) as tmp:
        home = Path(tmp)
        for directory in ('config', 'data', 'cache', 'runtime', 'state', 'tmp', 'socket'):
            (home / directory).mkdir(mode=0o700)
        env = {'HOME': tmp, 'ZDOTDIR': tmp, 'PATH': os.defpath, 'TERM': 'xterm-256color',
               'SHELL': args.zsh, 'LANG': 'C', 'XDG_CONFIG_HOME': str(home / 'config'),
               'XDG_DATA_HOME': str(home / 'data'), 'XDG_CACHE_HOME': str(home / 'cache'),
               'XDG_STATE_HOME': str(home / 'state'), 'XDG_RUNTIME_DIR': str(home / 'runtime'),
               'TMPDIR': str(home / 'tmp'), 'ZELLIJ_SOCKET_DIR': str(home / 'socket')}
        {'rex': rex_test, 'zellij': zellij_test}[args.backend](args.binary, args.zsh, home, env)


if __name__ == '__main__':
    main()
