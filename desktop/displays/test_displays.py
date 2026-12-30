import importlib.util
import pathlib
import sys
import unittest

spec = importlib.util.spec_from_file_location("displays", pathlib.Path(__file__).with_name("niri-displays.py"))
displays = importlib.util.module_from_spec(spec)
spec.loader.exec_module(displays)


def output(x, y=0, transform="Normal"):
    return {"logical": {"x": x, "y": y, "transform": transform}}


class DisplayTests(unittest.TestCase):
    def test_ranking_and_disabled_rotated_output(self):
        values = {"left": output(-100, transform="90"), "main": output(0), "off": {"logical": None}}
        self.assertEqual(displays.active_outputs(values, ["main", "left", "off"]), ["main", "left"])

    def test_three_two_one_and_restore(self):
        workspaces = [{"name": str(i), "id": i + 100, "output": "other"} for i in range(1, 10)]
        workspaces.append({"name": "extra", "id": 999, "output": "other"})
        for outputs, expected in [(["a", "b", "c"], "aaabbbccc"), (["a", "b"], "aaabbbbbb"), (["a"], "aaaaaaaaa"), (["a", "b", "c"], "aaabbbccc")]:
            for wid, target in displays.plan(outputs, workspaces):
                next(w for w in workspaces if w["id"] == wid)["output"] = target
            self.assertEqual("".join(w["output"] for w in workspaces[:9]), expected)
            self.assertEqual(workspaces[-1]["output"], "other")
            self.assertEqual(displays.plan(outputs, workspaces), [])

    def test_missing_workspace_fails(self):
        with self.assertRaises(RuntimeError):
            displays.plan(["a"], [])
        self.assertEqual(displays.plan([], []), [])

class IpcTests(unittest.TestCase):
    def test_event_stream_and_id_requests(self):
        import json
        import os
        import socket
        import subprocess
        import tempfile
        import threading
        import time

        with tempfile.TemporaryDirectory() as directory:
            socket_path = str(pathlib.Path(directory) / 'niri.sock')
            server = socket.socket(socket.AF_UNIX)
            server.bind(socket_path)
            server.listen()
            server.settimeout(0.1)
            workspaces = [{"name": str(i), "id": i + 100, "output": "a"} for i in range(1, 10)]
            outputs = {"a": output(0), "b": output(100)}
            actions = []
            queries = []
            event_stream = []
            stopped = threading.Event()
            def serve():
                while not stopped.is_set():
                    try:
                        conn, _ = server.accept()
                    except socket.timeout:
                        continue
                    with conn:
                        data = b''
                        while not data.endswith(b'\n'):
                            data += conn.recv(4096)
                        message = json.loads(data)
                        if message == 'EventStream':
                            conn.sendall(b'{"Ok":"Handled"}\n')
                            conn.sendall(b'{"WorkspacesChanged":{"workspaces":[]}}\n')
                            event_stream.append(conn.dup())
                        elif message == 'Outputs':
                            queries.append(message)
                            conn.sendall((json.dumps({"Ok": {"Outputs": outputs}}) + '\n').encode())
                        elif message == 'Workspaces':
                            conn.sendall((json.dumps({"Ok": {"Workspaces": workspaces}}) + '\n').encode())
                        else:
                            action = message['Action']['MoveWorkspaceToMonitor']
                            actions.append(action)
                            next(w for w in workspaces if w['id'] == action['reference']['Id'])['output'] = action['output']
                            conn.sendall(b'{"Ok":"Handled"}\n')
            thread = threading.Thread(target=serve, daemon=True)
            thread.start()
            env = dict(os.environ, NIRI_SOCKET=socket_path)
            process = subprocess.Popen([sys.executable, str(pathlib.Path(__file__).with_name('niri-displays.py'))], env=env, stderr=subprocess.PIPE)
            try:
                deadline = time.monotonic() + 3
                while len(actions) < 6 and time.monotonic() < deadline:
                    time.sleep(0.01)
                self.assertEqual([a['reference'] for a in actions], [{'Id': i} for i in range(104, 110)])
                self.assertTrue(all(a['output'] == 'b' for a in actions))
                event_stream[0].sendall(b'{"WorkspacesChanged":{"workspaces":[]}}\n')
                deadline = time.monotonic() + 3
                while len(queries) < 2 and time.monotonic() < deadline:
                    time.sleep(0.01)
                self.assertEqual(len(queries), 2)
                self.assertEqual(len(actions), 6)
            finally:
                process.terminate()
                process.wait(timeout=3)
                process.stderr.close()
                stopped.set()
                thread.join(timeout=3)
                for conn in event_stream:
                    conn.close()
                server.close()


if __name__ == "__main__":
    unittest.main()
