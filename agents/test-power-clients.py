"""Check candidate output without installing or starting any agent."""
import json
import subprocess
import tomllib
from pathlib import Path

root = Path(__file__).resolve().parent
def render(trusted):
    result = subprocess.run(["nix", "--extra-experimental-features", "nix-command", "eval", "--json", "--impure", "--expr",
        f"import ./power-clients.nix {{ pkgs = {{}}; trusted = {str(trusted).lower()}; }}"],
        cwd=root, capture_output=True, text=True, check=True)
    output = json.loads(result.stdout)
    assert output["sessionVariables"] == {
        "AGY_CLI_DISABLE_AUTO_UPDATE": "true", "COPILOT_AUTO_UPDATE": "false",
        "OPENCODE_DISABLE_AUTOUPDATE": "true", "GEMINI_CLI_DISABLE_AUTO_UPDATE": "1",
        "DISABLE_AUTOUPDATER": "1", "PI_OFFLINE": "1",
    }
    files = output["files"]
    prefix = ".config/setup/desired/"
    assert all(name.startswith(prefix) and ".." not in Path(name).parts for name in files)
    return {name.removeprefix(prefix): (tomllib.loads(value) if name.endswith(".toml") else json.loads(value)) for name, value in files.items()}

base, trusted = render(False), render(True)
assert base["opencode-settings.json"] == {"update": "disable"}
oc = trusted["opencode-settings.json"]
assert oc["update"] == "disable" and oc["share"] == "disabled"
assert oc["model"] == "opencode-go/kimi-k3.2-flash" and oc["default_agent"] == "build"
assert oc["experimental"] == {"subagent_depth": 16}
assert oc["plugins"] == [
    "-opencode.provider.claude-context-caps",
    "-opencode.provider.openai-context-caps",
]
allow_all = [
    {"action": "*", "resource": "*", "effect": "allow"},
    {"action": "artifact_publish", "resource": "*", "effect": "allow"},
]
assert oc["permissions"] == allow_all
assert oc["compaction"] == {"auto": True, "background": True, "buffer": "1%", "keep": {"tokens": 50000}}
assert oc["agents"] == {
    "build": {"model": "opencode-go/kimi-k3.2-flash#max", "permissions": allow_all},
    "compaction": {"model": "opencode-go/kimi-k3.2-flash#max"},
}
def render_oc(args):
    custom = subprocess.run(["nix", "--extra-experimental-features", "nix-command", "eval", "--json", "--impure", "--expr",
        f'import ./power-clients.nix {{ pkgs = {{}}; trusted = true; {args} }}'],
        cwd=root, capture_output=True, text=True, check=True)
    return json.loads(json.loads(custom.stdout)["files"][".config/setup/desired/opencode-settings.json"])
custom_oc = render_oc('opencodeModel = "openai/gpt-6.2-sol"; opencodeEffort = "high";')
assert custom_oc["model"] == "openai/gpt-6.2-sol"
assert custom_oc["agents"]["build"]["model"] == "openai/gpt-6.2-sol#high"
# A custom model without an explicit effort keeps its own default variant, and
# multi-segment provider model IDs are accepted.
custom_oc = render_oc('opencodeModel = "openrouter/anthropic/claude-test";')
assert custom_oc["model"] == "openrouter/anthropic/claude-test"
assert custom_oc["agents"]["build"]["model"] == "openrouter/anthropic/claude-test"
for bad in ('opencodeModel = "bad";', 'opencodeEffort = "ludicrous";'):
    result = subprocess.run(["nix", "--extra-experimental-features", "nix-command", "eval", "--json", "--impure", "--expr",
        f'import ./power-clients.nix {{ pkgs = {{}}; trusted = true; {bad} }}'],
        cwd=root, capture_output=True, text=True, check=False)
    assert result.returncode != 0 and "assertion" in result.stderr
assert base["gemini-settings.json"] == {"general": {"enableAutoUpdate": False}}
assert trusted["gemini-settings.json"]["general"]["defaultApprovalMode"] == "auto_edit"
gemini = trusted["gemini-settings.json"]
assert gemini["model"] == {"maxSessionTurns": -1, "compressionThreshold": 0.99}
assert gemini["tools"]["shell"]["inactivityTimeout"] == 900
assert gemini["general"]["enableNotifications"] and gemini["security"]["folderTrust"]["enabled"]
assert base["kimi-settings.toml"] == {"telemetry": False, "thinking": {"enabled": True, "effort": "high"}}
assert trusted["kimi-settings.toml"]["default_permission_mode"] == "auto"
assert all(trusted["kimi-settings.toml"][section][key] == 0 for section, key in [("task", "bash_task_timeout_s"), ("subagent", "timeout_ms"), ("swarm", "timeout_ms")])
assert trusted["kimi-settings.toml"]["loop_control"] == {
    "compaction_trigger_ratio": 0.99, "reserved_context_size": 16384
}
assert base["kimi-tui-settings.toml"] == {"upgrade": {"auto_install": False}}
assert base["copilot-settings.json"] == {"autoUpdate": False, "effortLevel": "high"}
assert trusted["copilot-settings.json"]["defaultPermissionMode"] == "allow-all"
assert "cursor-cli-settings.json" not in base
assert "cursor-cli-settings.json" not in trusted
assert trusted["antigravity-cli-settings.json"] == {"toolPermission": "always-proceed", "notifications": True}
assert "antigravity-cli-settings.json" not in base
assert base["grok-settings.toml"] == {"cli": {"auto_update": False}}
assert trusted["grok-settings.toml"]["ui"]["permission_mode"] == "always-approve"
assert set(base) == {
    "copilot-settings.json", "gemini-settings.json", "grok-settings.toml",
    "kimi-settings.toml", "kimi-tui-settings.toml", "opencode-settings.json",
}
assert set(trusted) == set(base) | {"antigravity-cli-settings.json"}
print("candidate fragments parse and trusted modes require opt-in")

subprocess.run(["python3", "-B", root.parent / "harnesses/test-plugins.py"], check=True)
