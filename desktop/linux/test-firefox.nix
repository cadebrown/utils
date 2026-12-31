# Validate the fixed installer archives without launching a browser or profile.
{ pkgs }:
let
  policies = import ./firefox-extensions.nix { inherit pkgs; };
  manifest = pkgs.writeText "firefox-workstation-extensions.json" (builtins.toJSON policies);
in pkgs.runCommand "check-firefox-workstation-extensions" {
  nativeBuildInputs = [ pkgs.python3 ];
} ''
  python3 -IB - ${manifest} > "$out" <<'PY'
  import json
  from pathlib import Path
  import sys
  from zipfile import ZipFile

  policies = json.loads(Path(sys.argv[1]).read_text())
  assert len(policies) == 3
  for name, policy in policies.items():
      url = policy["install_url"]
      assert url.startswith("file:///nix/store/") and policy["updates_disabled"]
      file = Path(url.removeprefix("file://"))
      with ZipFile(file) as archive:
          data = json.loads(archive.read("manifest.json"))
          gecko = data.get("browser_specific_settings", data.get("applications"))["gecko"]
          assert gecko["id"] == name
          assert file.name.endswith("-" + data["version"] + ".xpi")
          assert archive.read("META-INF/mozilla.rsa")
          print(name, data["version"])
  PY
''
