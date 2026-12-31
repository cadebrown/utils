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
assert base["gemini-settings.json"] == {"general": {"enableAutoUpdate": False}}
assert trusted["gemini-settings.json"]["general"]["defaultApprovalMode"] == "auto_edit"
gemini = trusted["gemini-settings.json"]
assert gemini["model"] == {"maxSessionTurns": -1, "compressionThreshold": 0.9}
assert gemini["tools"]["shell"]["inactivityTimeout"] == 900
assert gemini["general"]["enableNotifications"] and gemini["security"]["folderTrust"]["enabled"]
assert base["kimi-settings.toml"] == {"telemetry": False, "thinking": {"enabled": True, "effort": "high"}}
assert trusted["kimi-settings.toml"]["default_permission_mode"] == "auto"
assert all(trusted["kimi-settings.toml"][section][key] == 0 for section, key in [("task", "bash_task_timeout_s"), ("subagent", "timeout_ms"), ("swarm", "timeout_ms")])
assert base["kimi-tui-settings.toml"] == {"upgrade": {"auto_install": False}}
assert base["devin-settings.json"] == {"auto_update": False}
assert trusted["devin-settings.json"] == {"auto_update": False, "permission_mode": "dangerous"}
assert base["copilot-settings.json"] == {"autoUpdate": False, "effortLevel": "high"}
assert trusted["copilot-settings.json"]["defaultPermissionMode"] == "allow-all"
assert "cursor-cli-settings.json" not in base
assert trusted["cursor-cli-settings.json"] == {
    "approvalMode": "unrestricted", "notifications": True, "autoAcceptWebSearch": False,
    "exploreSubagentModel": "default",
}
assert trusted["antigravity-cli-settings.json"] == {"toolPermission": "always-proceed", "notifications": True}
assert "antigravity-cli-settings.json" not in base
assert base["grok-settings.toml"] == {"cli": {"auto_update": False}}
assert trusted["grok-settings.toml"]["ui"]["permission_mode"] == "always-approve"
assert len(base) == 7 and len(trusted) == 9
print("candidate fragments parse and trusted modes require opt-in")

subprocess.run(["python3", "-B", root.parent / "harnesses/test-plugins.py"], check=True)
