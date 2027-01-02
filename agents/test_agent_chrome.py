#!/usr/bin/env python3
"""Exercise agent-chrome with a fake Chrome and a disposable profile."""

from __future__ import annotations

import json
import os
import socket
import subprocess
import sys
import tempfile
import textwrap
import threading
import time
import unittest
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SCRIPT = ROOT / "agent_chrome.py"
sys.path.insert(0, str(ROOT))
import agent_chrome  # noqa: E402


def free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


FAKE_CHROME = textwrap.dedent(
    """\
    #!/usr/bin/env python3
    import json
    import os
    import signal
    import subprocess
    import sys
    from http.server import BaseHTTPRequestHandler, HTTPServer

    port = None
    profile = None
    for arg in sys.argv[1:]:
        if arg.startswith("--remote-debugging-port="):
            port = int(arg.split("=", 1)[1])
        if arg.startswith("--user-data-dir="):
            profile = arg.split("=", 1)[1]
    if port is None or profile is None:
        sys.exit("fake chrome needs a debugging port and user-data-dir")
    os.makedirs(os.path.join(profile, "Default"), exist_ok=True)
    log = os.environ.get("FAKE_CHROME_ARGS")
    if log:
        with open(log, "w", encoding="utf-8") as handle:
            json.dump(sys.argv[1:], handle)
    helper_log = os.environ.get("FAKE_CHROME_HELPER_LOG")
    if helper_log:
        helper = subprocess.Popen(
            [
                sys.executable,
                "-c",
                "import signal,sys,time; signal.signal(signal.SIGTERM, lambda *_: open(sys.argv[1],'w').write('term')); time.sleep(30)",
                helper_log,
                "--type=renderer",
                "--user-data-dir=" + profile,
            ]
        )
        with open(helper_log + ".pid", "w", encoding="utf-8") as handle:
            handle.write(str(helper.pid))

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path != "/json/version":
                self.send_error(404)
                return
            body = json.dumps({"webSocketDebuggerUrl": "ws://127.0.0.1/devtools/browser/test"}).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, format, *args):
            return

    HTTPServer(("127.0.0.1", port), Handler).serve_forever()
    """
)

SLEEPY_CHROME = textwrap.dedent(
    """\
    #!/usr/bin/env python3
    import time
    time.sleep(30)
    """
)

FAKE_MCP = textwrap.dedent(
    """\
    #!/usr/bin/env python3
    import json
    import os
    import sys
    from pathlib import Path
    Path(os.environ["FAKE_MCP_LOG"]).write_text(json.dumps(sys.argv))
    """
)


class ForeignCdp(threading.Thread):
    def __init__(self, port: int):
        super().__init__(daemon=True)
        self.port = port
        self.server = None

    def run(self):
        class Handler(BaseHTTPRequestHandler):
            def do_GET(self):
                body = json.dumps(
                    {"webSocketDebuggerUrl": "ws://127.0.0.1/devtools/browser/foreign"}
                ).encode()
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def log_message(self, format, *args):
                return

        self.server = HTTPServer(("127.0.0.1", self.port), Handler)
        self.server.serve_forever()

    def stop(self):
        if self.server is not None:
            self.server.shutdown()
            self.server.server_close()


class AgentChromeTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name) / "agent-chrome"
        self.profile = self.root / "profile"
        self.port = free_port()
        self.chrome = Path(self.tmp.name) / "fake-chrome"
        self.chrome.write_text(FAKE_CHROME)
        self.chrome.chmod(0o755)
        self.mcp = Path(self.tmp.name) / "fake-mcp"
        self.mcp.write_text(FAKE_MCP)
        self.mcp.chmod(0o755)
        self.mcp_log = Path(self.tmp.name) / "mcp-args.json"
        self.chrome_args = Path(self.tmp.name) / "chrome-args.json"
        self.env = os.environ.copy()
        self.env.update(
            {
                "HOME": self.tmp.name,
                "AGENT_CHROME_DIR": str(self.root),
                "AGENT_CHROME_PORT": str(self.port),
                "AGENT_CHROME_BIN": str(self.chrome),
                "AGENT_CHROME_DEVTOOLS_MCP": str(self.mcp),
                "AGENT_CHROME_PLAYWRIGHT_MCP": str(self.mcp),
                "AGENT_CHROME_GRAPHICAL": "1",
                "FAKE_MCP_LOG": str(self.mcp_log),
                "FAKE_CHROME_ARGS": str(self.chrome_args),
                "AGENT_CHROME_STOP_TIMEOUT": "1",
            }
        )
        self.foreign = None
        self.victim = None

    def tearDown(self):
        subprocess.run(
            [sys.executable, "-IB", str(SCRIPT), "stop"],
            env=self.env,
            check=False,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        if self.foreign is not None:
            self.foreign.stop()
        if self.victim is not None and self.victim.poll() is None:
            self.victim.terminate()
            self.victim.wait()
        self.tmp.cleanup()

    def run_cmd(self, *args, check=True, env=None):
        return subprocess.run(
            [sys.executable, "-IB", str(SCRIPT), *args],
            env=env or self.env,
            check=check,
            text=True,
            capture_output=True,
        )

    def test_start_status_stop(self):
        started = self.run_cmd("start", "--json")
        state = json.loads(started.stdout)
        self.assertTrue(state["running"])
        self.assertTrue(state["ownedProcess"])
        self.assertFalse(state["headless"])
        self.assertEqual(state["port"], self.port)
        self.assertEqual(state["profile"], str(self.profile.resolve()))
        args = json.loads(self.chrome_args.read_text())
        self.assertIn("--no-startup-window", args)
        self.assertNotIn("--headless=new", args)
        again = json.loads(self.run_cmd("start", "--json").stdout)
        self.assertEqual(again["pid"], state["pid"])
        stopped = json.loads(self.run_cmd("stop", "--json").stdout)
        self.assertFalse(stopped["running"])
        self.assertFalse(stopped["ownedProcess"])

    def test_status_does_not_create_or_start(self):
        result = self.run_cmd("status", "--json")
        state = json.loads(result.stdout)
        self.assertFalse(state["running"])
        self.assertFalse(self.root.exists())

    def test_check_reports_missing_setup_without_starting(self):
        result = self.run_cmd("check", "--json", check=False)
        self.assertEqual(result.returncode, 1)
        state = json.loads(result.stdout)
        self.assertFalse(state["running"])
        self.assertFalse(state["ok"])
        self.assertTrue(any("setup" in problem for problem in state["problems"]))
        self.assertFalse(self.profile.exists())

    def test_refuses_default_chrome_profile(self):
        env = self.env.copy()
        env["AGENT_CHROME_DIR"] = str(Path(self.tmp.name) / "Library/Application Support/Google/Chrome")
        result = subprocess.run(
            [sys.executable, "-IB", str(SCRIPT), "status"],
            env=env,
            text=True,
            capture_output=True,
        )
        self.assertEqual(result.returncode, 2)
        self.assertIn("default user-data directory", result.stderr)

    def test_check_warns_without_failing_for_optional_signin(self):
        self.run_cmd("start")
        result = self.run_cmd("check", "--json")
        state = json.loads(result.stdout)
        self.assertTrue(state["ok"])
        self.assertTrue(any("1Password" in warning for warning in state["warnings"]))
        self.assertTrue(any("Google" in warning for warning in state["warnings"]))

    def test_check_ready_after_extension_and_signin_markers(self):
        self.run_cmd("start")
        extension = self.profile / "Default/Extensions/aeblfdkhhhdcdjpifhhbdiojplfjncoa/1.0"
        extension.mkdir(parents=True)
        (extension / "manifest.json").write_text("{}")
        (self.profile / "Default/Preferences").write_text(
            json.dumps({"account_info": [{"email": "person@example.test"}]})
        )
        result = self.run_cmd("check", "--json")
        state = json.loads(result.stdout)
        self.assertTrue(state["ok"])
        self.assertEqual(state["warnings"], [])
        self.assertNotIn("person@example.test", result.stdout)

    def test_concurrent_start_reuses_one_browser(self):
        results = []

        def launch():
            results.append(self.run_cmd("start", "--json"))

        threads = [threading.Thread(target=launch) for _ in range(2)]
        for thread in threads:
            thread.start()
        for thread in threads:
            thread.join()
        states = [json.loads(result.stdout) for result in results]
        self.assertEqual(states[0]["pid"], states[1]["pid"])
        self.assertTrue(all(state["running"] for state in states))

    def test_refuses_foreign_devtools_on_the_agent_port(self):
        self.foreign = ForeignCdp(self.port)
        self.foreign.start()
        deadline = time.time() + 2
        while time.time() < deadline:
            with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
                sock.settimeout(0.2)
                if sock.connect_ex(("127.0.0.1", self.port)) == 0:
                    break
            time.sleep(0.05)
        result = self.run_cmd("start", check=False)
        self.assertEqual(result.returncode, 2)
        self.assertIn("different browser", result.stderr)

    def test_mcp_devtools_attaches_without_printing_status(self):
        result = self.run_cmd("mcp-devtools")
        self.assertEqual(result.stdout, "")
        args = json.loads(self.mcp_log.read_text())
        self.assertIn(f"--browserUrl=http://127.0.0.1:{self.port}", args)
        self.assertIn("--backgroundNewPages", args)
        self.assertNotIn("--isolated", args)

    def test_mcp_playwright_attaches_over_cdp(self):
        result = self.run_cmd("mcp-playwright")
        self.assertEqual(result.stdout, "")
        args = json.loads(self.mcp_log.read_text())
        self.assertIn(f"--cdp-endpoint=http://127.0.0.1:{self.port}", args)
        self.assertNotIn("--isolated", args)

    def test_headless_start_without_a_display(self):
        env = self.env.copy()
        env["AGENT_CHROME_GRAPHICAL"] = "0"
        result = self.run_cmd("start", "--json", env=env)
        state = json.loads(result.stdout)
        self.assertTrue(state["running"])
        self.assertTrue(state["headless"])
        args = json.loads(self.chrome_args.read_text())
        self.assertIn("--headless=new", args)

    def test_setup_requires_a_display(self):
        env = self.env.copy()
        env["AGENT_CHROME_GRAPHICAL"] = "0"
        result = self.run_cmd("setup", check=False, env=env)
        self.assertEqual(result.returncode, 2)
        self.assertIn("graphical session", result.stderr)

    def test_setup_opens_a_window(self):
        result = self.run_cmd("setup")
        self.assertEqual(result.returncode, 0)
        args = json.loads(self.chrome_args.read_text())
        self.assertNotIn("--no-startup-window", args)
        self.assertNotIn("--headless=new", args)

    def test_stop_does_not_kill_a_reused_pid(self):
        self.victim = subprocess.Popen(["sleep", "30"])
        run = self.root / "run"
        run.mkdir(parents=True)
        (run / "agent-chrome.pid").write_text(f"{self.victim.pid}\n")
        self.run_cmd("stop")
        self.assertIsNone(self.victim.poll())

    def test_profile_match_is_exact(self):
        self.assertFalse(
            agent_chrome.owns_command(
                "chrome --user-data-dir=/tmp/agent-chrome/profile --foo",
                Path("/tmp/agent"),
            )
        )
        self.assertTrue(
            agent_chrome.owns_command(
                "chrome --user-data-dir=/tmp/agent/profile --foo",
                Path("/tmp/agent/profile"),
            )
        )

    def test_start_timeout_stops_the_launched_browser(self):
        sleepy = Path(self.tmp.name) / "sleepy-chrome"
        sleepy.write_text(SLEEPY_CHROME)
        sleepy.chmod(0o755)
        env = self.env.copy()
        env["AGENT_CHROME_BIN"] = str(sleepy)
        env["AGENT_CHROME_START_TIMEOUT"] = "1"
        result = self.run_cmd("start", check=False, env=env)
        self.assertEqual(result.returncode, 2)
        leftover = subprocess.check_output(["ps", "-axo", "command="], text=True)
        self.assertNotIn(str(sleepy), leftover)

    def test_stop_does_not_create_a_missing_profile(self):
        self.run_cmd("stop")
        self.assertFalse(self.root.exists())

    def test_setup_restarts_a_windowless_browser(self):
        started = json.loads(self.run_cmd("start", "--json").stdout)
        setup = self.run_cmd("setup")
        self.assertEqual(setup.returncode, 0)
        after = json.loads(self.run_cmd("status", "--json").stdout)
        self.assertNotEqual(after["pid"], started["pid"])
        args = json.loads(self.chrome_args.read_text())
        self.assertNotIn("--no-startup-window", args)
        self.assertNotIn("--headless=new", args)

    def test_headed_start_restarts_a_headless_browser(self):
        env = self.env.copy()
        env["AGENT_CHROME_HEADLESS"] = "1"
        started = json.loads(self.run_cmd("start", "--json", env=env).stdout)
        self.assertTrue(started["headless"])
        env["AGENT_CHROME_HEADLESS"] = "0"
        env["AGENT_CHROME_GRAPHICAL"] = "1"
        headed = json.loads(self.run_cmd("start", "--json", env=env).stdout)
        self.assertFalse(headed["headless"])
        self.assertNotEqual(headed["pid"], started["pid"])
        args = json.loads(self.chrome_args.read_text())
        self.assertNotIn("--headless=new", args)

    def test_stop_signals_the_browser_process_before_helpers(self):
        helper_log = Path(self.tmp.name) / "helper-term"
        env = self.env.copy()
        env["FAKE_CHROME_HELPER_LOG"] = str(helper_log)
        self.run_cmd("start", env=env)
        helper_pid = int(Path(str(helper_log) + ".pid").read_text())
        self.run_cmd("stop", env=env)
        self.assertFalse(helper_log.exists())
        try:
            os.kill(helper_pid, 0)
            alive = True
        except OSError:
            alive = False
        self.assertFalse(alive)


class RealChromeCookieTest(unittest.TestCase):
    def chrome_binary(self):
        candidates = [
            Path.home()
            / "Applications/Home Manager Apps/Google Chrome.app/Contents/MacOS/Google Chrome",
            Path("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"),
            Path("/usr/bin/google-chrome-stable"),
            Path("/usr/bin/google-chrome"),
        ]
        which = __import__("shutil").which
        for name in ("google-chrome-stable", "google-chrome", "chromium"):
            found = which(name)
            if found:
                candidates.append(Path(found))
        for candidate in candidates:
            if candidate.is_file() and os.access(candidate, os.X_OK):
                return candidate
        return None

    def test_stop_preserves_a_persistent_cookie(self):
        binary = self.chrome_binary()
        if binary is None:
            self.skipTest("Google Chrome is not installed")
        tmp = tempfile.TemporaryDirectory()
        root = Path(tmp.name) / "agent-chrome"
        port = free_port()
        env = os.environ.copy()
        env.update(
            {
                "AGENT_CHROME_DIR": str(root),
                "AGENT_CHROME_PORT": str(port),
                "AGENT_CHROME_BIN": str(binary),
                "AGENT_CHROME_HEADLESS": "1",
            }
        )
        try:
            started = subprocess.run(
                [sys.executable, "-IB", str(SCRIPT), "start", "--json"],
                env=env,
                check=True,
                text=True,
                capture_output=True,
            )
            self.assertTrue(json.loads(started.stdout)["running"])
            set_persistent_cookie(port, "agent_review", "persist-me")
            subprocess.run(
                [sys.executable, "-IB", str(SCRIPT), "stop"],
                env=env,
                check=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            restarted = subprocess.run(
                [sys.executable, "-IB", str(SCRIPT), "start", "--json"],
                env=env,
                check=True,
                text=True,
                capture_output=True,
            )
            self.assertTrue(json.loads(restarted.stdout)["running"])
            cookies = stored_cookies(port)
            self.assertTrue(
                any(
                    cookie.get("name") == "agent_review" and cookie.get("value") == "persist-me"
                    for cookie in cookies
                )
            )
        finally:
            subprocess.run(
                [sys.executable, "-IB", str(SCRIPT), "stop"],
                env=env,
                check=False,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            tmp.cleanup()


def set_persistent_cookie(port: int, name: str, value: str) -> None:
    ws = CdpSocket(cdp_ws_url(port))
    try:
        created = ws.call("Target.createTarget", {"url": "https://example.com"}, 1)
        attached = ws.call(
            "Target.attachToTarget",
            {"targetId": created["result"]["targetId"], "flatten": True},
            2,
        )
        session = attached["result"]["sessionId"]
        ws.call("Network.enable", {}, 3, session)
        result = ws.call(
            "Network.setCookie",
            {
                "name": name,
                "value": value,
                "url": "https://example.com",
                "domain": "example.com",
                "path": "/",
                "expires": time.time() + 86400,
                "secure": True,
            },
            4,
            session,
        )
        if not result.get("result", {}).get("success"):
            raise AssertionError(f"could not set cookie: {result}")
    finally:
        ws.close()


def stored_cookies(port: int) -> list[dict]:
    ws = CdpSocket(cdp_ws_url(port))
    try:
        result = ws.call("Storage.getCookies", {}, 1)
        return result.get("result", {}).get("cookies", [])
    finally:
        ws.close()


def cdp_ws_url(port: int) -> str:
    import urllib.request

    with urllib.request.urlopen(f"http://127.0.0.1:{port}/json/version", timeout=3) as response:
        return json.load(response)["webSocketDebuggerUrl"]


class CdpSocket:
    def __init__(self, url: str, timeout: float = 8.0):
        import base64
        import socket
        import struct

        if not url.startswith("ws://"):
            raise AssertionError(url)
        hostport, _, path = url[5:].partition("/")
        host, _, port_text = hostport.partition(":")
        self._struct = struct
        self.sock = socket.create_connection((host, int(port_text or 80)), timeout=timeout)
        self.sock.settimeout(timeout)
        key = base64.b64encode(os.urandom(16)).decode()
        request = (
            f"GET /{path} HTTP/1.1\r\n"
            f"Host: {hostport}\r\n"
            "Upgrade: websocket\r\n"
            "Connection: Upgrade\r\n"
            f"Sec-WebSocket-Key: {key}\r\n"
            "Sec-WebSocket-Version: 13\r\n"
            "\r\n"
        )
        self.sock.sendall(request.encode())
        buf = b""
        while b"\r\n\r\n" not in buf:
            chunk = self.sock.recv(4096)
            if not chunk:
                raise AssertionError("DevTools websocket handshake closed")
            buf += chunk
        self.buf = buf.split(b"\r\n\r\n", 1)[1]

    def _recvn(self, size: int) -> bytes:
        while len(self.buf) < size:
            chunk = self.sock.recv(4096)
            if not chunk:
                raise AssertionError("DevTools websocket closed")
            self.buf += chunk
        out, self.buf = self.buf[:size], self.buf[size:]
        return out

    def _recv_json(self) -> dict:
        while True:
            header = self._recvn(2)
            opcode = header[0] & 0x0F
            masked = header[1] & 0x80
            length = header[1] & 0x7F
            if length == 126:
                length = self._struct.unpack("!H", self._recvn(2))[0]
            elif length == 127:
                length = self._struct.unpack("!Q", self._recvn(8))[0]
            mask = self._recvn(4) if masked else b""
            payload = self._recvn(length)
            if masked:
                payload = bytes(byte ^ mask[i % 4] for i, byte in enumerate(payload))
            if opcode in (0x1, 0x2):
                return json.loads(payload.decode())

    def call(self, method: str, params: dict, ident: int, session: str | None = None) -> dict:
        message = {"id": ident, "method": method, "params": params}
        if session:
            message["sessionId"] = session
        data = json.dumps(message).encode()
        mask = os.urandom(4)
        header = bytearray([0x81])
        length = len(data)
        if length < 126:
            header.append(0x80 | length)
        elif length < 65536:
            header.append(0x80 | 126)
            header.extend(self._struct.pack("!H", length))
        else:
            header.append(0x80 | 127)
            header.extend(self._struct.pack("!Q", length))
        header.extend(mask)
        masked = bytes(byte ^ mask[i % 4] for i, byte in enumerate(data))
        self.sock.sendall(bytes(header) + masked)
        deadline = time.time() + 8
        while time.time() < deadline:
            payload = self._recv_json()
            if payload.get("id") == ident:
                return payload
        raise TimeoutError(method)

    def close(self) -> None:
        self.sock.close()


if __name__ == "__main__":
    unittest.main()
