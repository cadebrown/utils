"""Evaluate both targets. --clients additionally checks Claude Code and OpenCode 1.x."""

import argparse
import json
import os
import re
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BASE = Path(".config/agents/lsp")


def evaluate():
    expression = """
      let
        nixpkgs = (import ./nix/test-nixpkgs.nix);
        check = system: import ./development/test-agents.nix {
          pkgs = nixpkgs.legacyPackages.${system};
        };
      in nixpkgs.lib.genAttrs [ "aarch64-darwin" "x86_64-linux" ] check
    """
    return json.loads(subprocess.check_output([
        os.environ.get("NIX", "nix"), "--extra-experimental-features", "nix-command flakes",
        "eval", "--impure", "--json", "--expr", expression,
    ], cwd=ROOT, timeout=120))


def registry(data):
    servers = data["languages"]
    files = {Path(name): json.loads(text) for name, text in data["files"].items()}
    assert files[BASE / "servers.json"] == servers
    assert files[BASE / "claude/.claude-plugin/plugin.json"]["name"] == "development-lsp"
    claude = files[BASE / "claude/.lsp.json"]
    opencode = files[BASE / "opencode-v1.json"]["lsp"]
    assert set(claude) == set(servers) - {"ruff"}
    assert {k for k, v in opencode.items() if not v.get("disabled")} == set(servers)
    assert opencode["pyright"] == opencode["deno"] == {"disabled": True}
    seen = {}
    for name, spec in servers.items():
        assert spec["group"] and spec["extensionToLanguage"]
        assert opencode[name] == {
            "command": [spec["command"], *spec["args"]],
            "extensions": sorted(spec["extensionToLanguage"]),
        }
        if name == "ruff":
            continue
        assert claude[name] == {k: v for k, v in spec.items() if k != "group"}
        for ext in spec["extensionToLanguage"]:
            assert ext.startswith(".") and ext not in seen, (name, ext)
            seen[ext] = name
    expected = {
        ".rs": "rust", ".py": "ty", ".lean": "lean", ".cu": "clangd", ".cuh": "clangd",
        ".cpp": "clangd", ".mm": "clangd", ".cmake": "cmake", ".s": "asm", ".mlir": "mlir",
        ".td": "tablegen", ".pdll": "pdll", ".tsx": "typescript", ".go": "gopls", ".swift": "sourcekit-lsp",
        ".zig": "zls", ".java": "jdtls", ".jl": "julials", ".R": "r", ".lua": "lua-ls",
        ".nix": "nixd", ".sh": "bash", ".yml": "yaml-ls", ".toml": "taplo", ".bzl": "starpls",
        ".proto": "protols", ".tf": "terraform",
        ".rb": "ruby-lsp", ".gemspec": "ruby-lsp", ".sv": "svls", ".svh": "svls",
        ".v": "svls", ".vh": "svls",
        ".md": "marksman", ".markdown": "marksman", ".sql": "sqls",
        ".dockerfile": "dockerfile", ".Dockerfile": "dockerfile", ".just": "just",
        ".html": "html", ".htm": "html", ".css": "css", ".scss": "css", ".less": "css",
        ".json": "json", ".jsonc": "json", ".tex": "texlab", ".bib": "texlab",
        ".typ": "tinymist", ".qmd": "harper",
    }
    assert expected.items() <= seen.items()
    assert ".txt" not in seen and ".ll" not in seen
    assert opencode["typescript"]["command"] == ["tsc", "--lsp", "--stdio"]
    assert opencode["ruby-lsp"]["command"] == ["ruby-lsp"]
    assert opencode["svls"]["command"] == ["svls"]
    assert data["nil"]["command"] == "nil" and data["nil"]["args"] == ["--stdio"]
    for name, command in {
        "marksman": ["marksman", "server"], "sqls": ["sqls"], "just": ["just-lsp"],
        "dockerfile": ["docker-langserver", "--stdio"], "texlab": ["texlab", "run"],
        "tinymist": ["tinymist", "lsp"], "harper": ["harper-ls", "--stdio"],
        **{key: [f"vscode-{key}-language-server", "--stdio"] for key in ("html", "css", "json")},
    }.items():
        assert opencode[name]["command"] == command, name


def java(script, home):
    binary = home / "bin/jdtls"
    binary.parent.mkdir()
    binary.write_text('#!/bin/sh\nprintf "%s\\n" "$@"\n')
    binary.chmod(0o755)
    env = {"HOME": str(home), "PATH": str(binary.parent) + os.pathsep + os.environ["PATH"]}

    def workspace(parent):
        cwd = home / parent / "src"
        cwd.mkdir(parents=True, exist_ok=True)
        # Bash treats a socket on stdin as a remote login and resets PATH at startup.
        output = subprocess.check_output(
            ["bash", "-c", script, "jdtls-project", "two words"], env=env, cwd=cwd, text=True,
            stdin=subprocess.DEVNULL,
        ).splitlines()
        assert output[0] == "-data" and output[2:] == ["two words"]
        cache = Path(output[1])
        assert cache.is_dir() and cache.parent == home / ".cache/jdtls"
        return cache

    assert workspace("first") == workspace("first") != workspace("second")


def clients(data, home, extra, formats):
    for name, text in data["files"].items():
        target = home / name
        target.parent.mkdir(exist_ok=True, parents=True)
        # Home Manager links individual files out of the plugin directory.
        managed = home / "managed" / name
        managed.parent.mkdir(exist_ok=True, parents=True)
        managed.write_text(text)
        target.symlink_to(managed)
    project = home / "example"
    project.mkdir()
    base = home / BASE
    env = {
        "HOME": str(home), "PATH": os.environ["PATH"], "XDG_CONFIG_HOME": str(home / ".config"),
        "XDG_DATA_HOME": str(home / ".local/share"), "XDG_STATE_HOME": str(home / ".local/state"),
        "XDG_CACHE_HOME": str(home / ".cache"), "CLAUDE_CONFIG_DIR": str(home / ".claude"),
        "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1", "ANTHROPIC_BASE_URL": "http://127.0.0.1:1",
        "OPENCODE_DISABLE_MODELS_FETCH": "true", "OPENCODE_DISABLE_AUTOUPDATE": "true",
        "OPENCODE_DISABLE_LSP_DOWNLOAD": "true", "OPENCODE_CONFIG": str(base / "opencode-v1.json"),
    }

    def run(*args, request=""):
        # OpenCode 1.x can exit before the entire config reaches a stdout pipe.
        with tempfile.TemporaryFile(mode="w+") as output:
            subprocess.run(args, cwd=project, env=env, text=True, input=request,
                           stdout=output, check=True, timeout=30)
            output.seek(0)
            return output.read()

    run("claude", "plugin", "validate", base / "claude")
    log = home / "init.log"
    # Manifest validation alone does not parse .lsp.json. Initialize the real
    # plugin manager without sending a model request, then check every handler.
    run("claude", "--plugin-dir", base / "claude", "--debug-file", log,
        "--print", "--verbose", "--output-format", "stream-json", "--input-format", "stream-json",
        "--strict-mcp-config", "--mcp-config", '{"mcpServers":{}}',
        request='{"type":"control_request","request_id":"init","request":{"subtype":"initialize"}}\n')
    registered = re.findall(r"Registered diagnostics handler for plugin:development-lsp:([\w-]+)", log.read_text())
    assert set(registered) == set(data["languages"]) - {"ruff"}, registered
    assert run("opencode", "--version").startswith("1."), "This probe targets OpenCode 1.x."
    config = json.loads(run("opencode", "debug", "config"))
    assert config["lsp"] == json.loads((base / "opencode-v1.json").read_text())["lsp"]

    def diagnostics(name, text):
        source = project / name
        source.write_text(text)
        result = json.loads(run("opencode", "debug", "lsp", "diagnostics", source))
        return result[str(source)]

    (project / "package.json").write_text('{"name":"example"}')
    for name, text, codes in [
        ("probe.cpp", "int main() { return missing_value; }\n", {"undeclared_var_use"}),
        ("probe.ts", 'export const expected: number = "text";\n', {2322}),
        ("probe.py", 'import os\n\nnumber: int = "text"\n', {"F401", "invalid-assignment"}),
    ]:
        rows = diagnostics(name, text)
        assert codes <= {row["code"] for row in rows}, rows
    print("Claude registered the plugin. OpenCode returned clangd, TypeScript, Ruff and ty diagnostics.")
    if formats:
        for name, text, source, code in [
            ("image.dockerfile", "FROM scratch\nINVALID test\n", "dockerfile-utils", 38),
            ("task.just", "smoke:\n  echo {{missing}}\n", "just-lsp", "undefined-identifier"),
            ("data.json", '{"hello": false,}\n', "json", 519),
            ("main.tex", "\\begin{itemize}\n\\end{enumerate}\n", "texlab", 3),
            ("main.typ", "= Heading\n#let x = unknown\n", "typst", None),
            ("guide.qmd", "This is is a sample.\n", "Harper", "RepeatedWords"),
        ]:
            rows = diagnostics(name, text)
            assert any(
                row.get("source") == source and
                (row.get("code") == code if code is not None else "unknown variable" in row["message"])
                for row in rows
            ), rows
        print("OpenCode returned Dockerfile, Just, JSON, LaTeX, Typst and Harper diagnostics.")
    if extra:
        rows = diagnostics("probe.sv", "module sample(input logic bad;\nendmodule\n")
        assert any(row["source"] == "svls" and row["severity"] == 1 for row in rows), rows
        # Prevent Ruby LSP from composing a bundle and installing gems on startup.
        gemfile = project / "Gemfile"
        gemfile.write_text('source "https://rubygems.org"\n')
        env["BUNDLE_GEMFILE"] = str(gemfile)
        run("bundle", "lock", "--local")
        env["BUNDLE_FROZEN"] = "true"
        rows = diagnostics("probe.rb", "class Example\n")
        assert any(row["source"] == "Prism" and row["severity"] == 1 for row in rows), rows
        print("OpenCode returned svls and Ruby LSP parse errors.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--clients", action="store_true")
    parser.add_argument("--extra-clients", action="store_true", help="Also probe Ruby LSP and svls")
    parser.add_argument("--formats", action="store_true", help="Also probe web and publishing diagnostics")
    options = parser.parse_args()
    targets = evaluate()
    for target, data in targets.items():
        registry(data)
        print(f"{target} registry and native configs passed.")
    with tempfile.TemporaryDirectory(prefix="language test ") as tmp:
        home = Path(tmp).resolve()
        java(targets["x86_64-linux"]["script"], home)
        if options.clients or options.extra_clients or options.formats:
            target = "aarch64-darwin" if os.uname().sysname == "Darwin" else "x86_64-linux"
            clients(targets[target], home, options.extra_clients, options.formats)
