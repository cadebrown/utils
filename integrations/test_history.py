"""Check session selection and, with --memex, a real watcher in a disposable home."""

import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
import tomllib


ROOT = Path(__file__).resolve().parent
SOURCES = [
    "claude",
    "codex",
    "cursor",
    "opencode",
    "pi",
    "copilot",
    "grok",
    "antigravity",
    "kimi",
]


def render(options, invalid=False):
    result = subprocess.run(
        [
            "nix",
            "--extra-experimental-features",
            "nix-command",
            "eval",
            "--impure",
            "--json",
            "--expr",
            f"import ./history.nix {{ {options} }}",
        ],
        cwd=ROOT,
        text=True,
        capture_output=True,
        timeout=20,
    )
    if invalid:
        assert result.returncode and "assertion" in result.stderr, result.stderr
        return None
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def verify(redact=True):
    assert render("")["args"] == []
    assert (
        tomllib.loads(render("redact = false;")["config"])["redaction"]["enabled"]
        is False
    )
    assert render('sourceHomes.CODEX_HOME = "/example/alternate home";')[
        "environment"
    ] == ["CODEX_HOME=/example/alternate home"]
    for bad in [
        'sourceHomes.MEMEX_SYNC_URL = "/example";',
        'sourceHomes.CODEX_HOME = "relative";',
        'redact = "never";',
        'sources = [ "unknown" ];',
        'sources = [ "codex" "codex" ];',
        'sources = [ "chatgpt" ];',
        'excludePaths = [ "" ];',
    ]:
        render(bad, invalid=True)
    profile = render(
        "redact = "
        + json.dumps(redact)
        + "; sources = [ "
        + " ".join(map(json.dumps, SOURCES))
        + ' ]; excludePaths = [ "**/skip-this/**" ];'
    )
    config = tomllib.loads(profile["config"])
    assert (
        config["index_service_mode"] == "continuous"
        and config["redaction"]["enabled"] is redact
    )
    for key in (
        "auto_index_on_search",
        "update_check",
        "include_reasoning",
        "token_usage",
        "index_service_web_ui",
        "index_service_mcp",
        "embeddings",
    ):
        assert config[key] is False
    assert config["redaction"]["egress"] is True
    assert config["exclude_paths"] == ["**/skip-this/**"]
    assert "sync" not in config and "dream" not in config
    args = profile["args"]
    assert [args[i + 1] for i, a in enumerate(args) if a == "--only-source"] == SOURCES
    print("Checked explicit providers, local defaults and invalid input.")
    return profile


def populate(home):
    # Use small source records with distinct terms so a correct count cannot
    # hide a missing provider. OpenCode's example is its legacy file layout.
    def put(name, data):
        file = home / name
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(data if isinstance(data, str) else json.dumps(data) + "\n")

    ts = "2026-10-01T10:00:00Z"
    put(
        ".codex/sessions/2026/10/01/rollout-2026-10-01T10-00-00-11111111-1111-4111-8111-111111111111.jsonl",
        "\n".join(
            json.dumps(x)
            for x in [
                {
                    "timestamp": ts,
                    "type": "session_meta",
                    "payload": {
                        "id": "11111111-1111-4111-8111-111111111111",
                        "timestamp": ts,
                        "cwd": "/example",
                        "source": "cli",
                    },
                },
                {
                    "timestamp": ts,
                    "type": "response_item",
                    "payload": {
                        "type": "message",
                        "role": "user",
                        "content": [
                            {"type": "input_text", "text": "codexcoverageword"}
                        ],
                    },
                },
            ]
        )
        + "\n",
    )
    put(
        ".cursor/projects/sample/agent-transcripts/session.jsonl",
        {
            "role": "user",
            "message": {"content": [{"type": "text", "text": "cursorcoverageword"}]},
        },
    )
    put(
        ".pi/agent/sessions/--example--/session.jsonl",
        {
            "type": "message",
            "id": "1",
            "timestamp": ts,
            "message": {
                "role": "user",
                "content": [{"type": "text", "text": "picoverageword"}],
            },
        },
    )
    put(
        ".copilot/session-state/11111111-1111-4111-8111-111111111111/events.jsonl",
        {
            "type": "user.message",
            "data": {"content": "copilotcoverageword", "interactionId": "i1"},
            "id": "e1",
            "timestamp": ts,
        },
    )
    put(
        ".grok/sessions/project/session/updates.jsonl",
        {
            "timestamp": 1700000000,
            "params": {
                "sessionId": "session",
                "update": {
                    "sessionUpdate": "user_message_chunk",
                    "content": {"type": "text", "text": "grokcoverageword"},
                },
                "_meta": {"eventId": "user-1"},
            },
        },
    )
    put(
        ".kimi-code/sessions/wd_project_0123456789ab/session/agents/main/wire.jsonl",
        {
            "type": "context.append_message",
            "agentId": "main",
            "time": 1700000000,
            "message": {
                "role": "user",
                "origin": {"kind": "user"},
                "toolCalls": [],
                "content": [{"type": "text", "text": "kimicoverageword"}],
            },
        },
    )
    put(
        ".gemini/antigravity-ide/brain/session/.system_generated/logs/transcript.jsonl",
        {
            "step_index": 0,
            "source": "USER_EXPLICIT",
            "type": "USER_INPUT",
            "status": "DONE",
            "created_at": ts,
            "content": "antigravitycoverageword",
        },
    )
    put(
        ".local/share/opencode/storage/message/ses_1/msg_1.json",
        {"id": "msg_1", "role": "user", "time": {"created": 1700000000000}},
    )
    put(
        ".local/share/opencode/storage/part/msg_1/part.json",
        {"type": "text", "text": "opencodecoverageword"},
    )
    put(".claude/projects/sample/memory/MEMORY.md", "# Memory\nclaudememoryfixture\n")
    put(".codex/memories/MEMORY.md", "# Memory\ncodexmemoryfixture\n")
    put(".codex/memories/unlisted.md", "# Memory\nunlistedmemoryfixture\n")


def service_script(executable, profile):
    # Render the same shell command used by both service managers.
    expr = """let lib = (builtins.getFlake (toString ./.)).inputs.nixpkgs.lib; in
      import ./integrations/history-command.nix {
        inherit lib;
        executable = builtins.getEnv "TEST_MEMEX";
        env = "/usr/bin/env";
        path = "/usr/bin:/bin";
        history = builtins.fromJSON (builtins.getEnv "TEST_HISTORY");
      }"""
    return subprocess.check_output(
        [
            "nix",
            "--extra-experimental-features",
            "nix-command flakes",
            "eval",
            "--impure",
            "--raw",
            "--expr",
            expr,
        ],
        env={
            **os.environ,
            "TEST_MEMEX": str(executable),
            "TEST_HISTORY": json.dumps(profile),
        },
        text=True,
        cwd=ROOT.parent,
        timeout=60,
    )


def watcher(executable, profile):
    with tempfile.TemporaryDirectory(prefix="history test ") as tmp:
        home = Path(tmp)
        env = {"HOME": tmp, "PATH": os.defpath}
        (home / ".memex").mkdir(mode=0o700)
        (home / ".memex/config.toml").write_text(profile["config"])
        project = home / ".claude/projects"

        def append(name, text, index):
            folder = project / name
            folder.mkdir(parents=True, exist_ok=True)
            with (folder / f"{name}.jsonl").open("a") as output:
                print(
                    json.dumps(
                        {
                            "type": "user",
                            "uuid": f"00000000-0000-4000-a000-{index:012d}",
                            "timestamp": f"2026-01-01T10:00:0{index}Z",
                            "cwd": "/example",
                            "sessionId": name,
                            "message": {"role": "user", "content": text},
                        }
                    ),
                    file=output,
                )

        def run(*cmd):
            p = subprocess.run(
                [
                    executable,
                    *cmd,
                    "--non-interactive",
                    "--no-update-check",
                    "--format",
                    "json",
                ],
                env=env,
                cwd=home,
                capture_output=True,
                text=True,
                timeout=15,
            )
            assert not p.returncode, p.stderr
            return json.loads(p.stdout)

        def search(word):
            return run(
                "search",
                word,
                "--machine",
                "local",
                "--mode",
                "lexical",
                "--limit",
                "3",
                "--fields",
                "source,session_id",
            )

        def expect(word):
            deadline = time.monotonic() + 35
            while time.monotonic() < deadline:
                assert daemon.poll() is None, log.read_text()
                if (home / ".memex/index/CURRENT").exists() and search(word):
                    return
                time.sleep(0.35)
            raise AssertionError(f"Watcher missed {word}: {log.read_text()[-1000:]}")

        populate(home)
        append("skip-this", "Only the private fixture has greencanvas", 1)
        append("sample", "Start with redwillow", 2)
        log = home / "watcher.log"
        with log.open("w") as errors:
            daemon = subprocess.Popen(
                ["/bin/sh", "-c", service_script(executable, profile)],
                env={**env, "CODEX_HOME": str(home / "not-selected")},
                cwd=home,
                stdout=errors,
                stderr=errors,
                umask=0o077,
            )
            try:
                expect("redwillow")
                for source in SOURCES:
                    word = (
                        "redwillow" if source == "claude" else source + "coverageword"
                    )
                    assert [row["source"] for row in search(word)] == [source], source
                for term in (
                    "claudememoryfixture",
                    "codexmemoryfixture",
                    "unlistedmemoryfixture",
                ):
                    hits = run(
                        "search",
                        term,
                        "--content",
                        "memories",
                        "--machine",
                        "local",
                        "--mode",
                        "lexical",
                    )
                    assert len(hits) == (0 if term.startswith("unlisted") else 1), term
                append("sample", "Correction to violetfern", 3)
                expect("violetfern")
                assert search("greencanvas") == []
                info = run("index", "stats")
                assert (
                    info["embeddings"] is False
                    and info["auto_index_on_search"] is False
                )
                assert info["ingest_failures"] == []
            finally:
                if daemon.poll() is None:
                    daemon.terminate()
                try:
                    daemon.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    daemon.kill()
                    daemon.wait()
    print(
        "Verified nine history formats, two memory sources, a later append and an excluded transcript."
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--memex",
        type=Path,
        help="path to the pinned Memex binary for an isolated live check",
    )
    options = parser.parse_args()
    if not __debug__:
        raise SystemExit("Enable Python assertions.")
    selection = verify()
    if options.memex:
        watcher(options.memex.resolve(), selection)
        watcher(options.memex.resolve(), verify(redact=False))
