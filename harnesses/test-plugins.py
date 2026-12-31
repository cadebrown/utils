"""Exercise plugin selection without installed clients, credentials or downloads."""
import json
from pathlib import Path
import subprocess
import tempfile

from harness_inspect import plugin_plan

ROOT = Path(__file__).resolve().parents[1]


def render(mac, expanded, extras="[]", invalid=False):
    expr = """
      let
        lib = (import ./nix/test-nixpkgs.nix).lib;
      in import ./harnesses/plugin-policy.nix {
        inherit lib;
        mac = %s; expanded = %s; claudeExtras = %s;
      }
    """ % (str(mac).lower(), str(expanded).lower(), extras)
    result = subprocess.run(
        ["nix", "eval", "--offline", "--impure", "--json", "--expr", expr],
        cwd=ROOT, capture_output=True, text=True,
    )
    if invalid:
        assert result.returncode != 0
        return None
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


basic = render(False, False)
preview = subprocess.check_output([
    "nix", "eval", "--offline", "--impure", "--json", "--expr",
    """
      let
        lib = (import ./nix/test-nixpkgs.nix).lib;
        render = files: (import ./nix/agent-preview.nix {
          inherit lib;
          files = {
            ".config/agents/catalog.json" = "{}";
            ".config/agents/clients.json" = "{}";
          } // files;
        }).".config".agents;
      in [
        (render {})
        (render { ".config/agents/plugin-policy.json" = "selected"; })
      ]
    """,
], cwd=ROOT, text=True)
before, after = json.loads(preview)
assert after == {**before, "plugin-policy.json": "selected"}
assert "plugin-policy.json" not in before
assert len(basic["manifest"]["entries"]) == 12
assert len(basic["codexSettings"]) == 6
assert len(basic["claudeSettings"]["enabledPlugins"]) == 6
assert set(basic["manifest"]["claudeSources"]) == {"claude-plugins-official"}
extra = '[ "rust-review@trailofbits" ]'
darwin = render(True, True, extra)
linux = render(False, True, extra)
assert len(darwin["manifest"]["entries"]) == 40
assert len(linux["manifest"]["entries"]) == 27
assert all(record["mode"] != "bundled" for record in linux["manifest"]["entries"].values())
for case in (darwin, linux):
    entries = case["manifest"]["entries"]
    assert set(entries) == set(case["catalog"])
    assert entries["pyright-lsp@claude-plugins-official"]["mode"] == "review"
    assert entries["rust-review@trailofbits"]["mode"] == "native"
    selected = set(case["codexSettings"]) | set(case["claudeSettings"]["enabledPlugins"])
    assert selected == {k for k, entry in entries.items() if entry["mode"] == "native"}
    markets = case["claudeSettings"]["extraKnownMarketplaces"]
    assert all(m["autoUpdate"] is False for m in markets.values())
    assert len(markets["trailofbits"]["source"]["ref"]) == 40
    assert "ref" not in markets["claude-plugins-official"]["source"]
render(True, False, extra, invalid=True)
render(True, True, '[ "unreviewed@example" ]', invalid=True)
render(True, True, '[ "rust-review@trailofbits" "rust-review@trailofbits" ]', invalid=True)

with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    clients = {k: {"plugins": {"status": "absent"}} for k in ["codex", "claude-code"]}
    policy = darwin["manifest"]

    def plan():
        return {row["id"]: row for row in plugin_plan(root, policy, clients)["selections"]}

    assert all(x["evidence"] == "absent" for x in plan().values())
    assert list(root.iterdir()) == []
    cache = root / ".codex/plugins/cache/openai-bundled/browser"
    cache.mkdir(parents=True)
    (cache / "version").mkdir()
    registry = root / ".claude/plugins/installed_plugins.json"
    registry.parent.mkdir(parents=True)
    name = "rust-review@trailofbits"
    registry.write_text(json.dumps({"plugins": {name: [{"scope": "user", "installPath": "private"}]}}))
    clients["claude-code"]["plugins"] = {"status": "present", "plugins": [{"id": name, "enabled": False}]}
    rows = plan()
    assert rows[name]["preference"] == "disabled" and rows[name]["evidence"] == "user receipt"
    assert rows["browser@openai-bundled"]["evidence"] == "cache"
    assert "private" not in str(rows)
    registry.write_text("{")
    assert plan()[name]["evidence"] == "unknown"
    registry.unlink()
    registry.symlink_to(cache)
    assert plan()[name]["evidence"] == "unknown"
    cache.rename(cache.parent / "former")
    cache.symlink_to(cache.parent / "former")
    assert plan()["browser@openai-bundled"]["evidence"] == "unknown"

print("Checked 40 desktop and 27 Linux plugin policy records, opt-ins, provider conflicts and cache evidence.")
