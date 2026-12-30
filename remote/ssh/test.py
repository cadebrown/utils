"""Check generated host selection with OpenSSH, without resolving or connecting."""
import json
from pathlib import Path
import subprocess
import tempfile


def render():
    # One Nix call, using the checkout's pinned nixpkgs on both platforms.
    expr = r"""
    let
      nixpkgs = (builtins.getFlake (toString ./.)).inputs.nixpkgs;
      test = system: let
        pkgs = nixpkgs.legacyPackages.${system};
        profile = args: (import ./remote/ssh ({
          inherit pkgs;
          hosts = [ "lab" "build" ];
        } // args)).files;
        fails = args: !(builtins.tryEval (builtins.deepSeq (profile args) true)).success;
      in {
        preview = profile {};
        fragment = profile { mode = "fragment"; };
        managed = profile { mode = "managed"; onePasswordHosts = [ "lab" ]; };
        keychain = if pkgs.stdenv.hostPlatform.isDarwin then profile {
          mode = "managed"; macKeychain = true; onePasswordHosts = [ "lab" ];
        } else null;
        isolated = profile { share = false; };
        empty = profile { hosts = []; };
        rejected = builtins.all fails [
          { hosts = [ "*" ]; } { hosts = [ "bad\nProxyCommand x" ]; }
          { hosts = [ "lab" "lab" ]; } { hosts = [ "bad host" ]; }
          { hosts = [ "-V" ]; } { mode = "invalid"; } { share = "no"; }
          { mode = "fragment"; hosts = []; } { onePasswordHosts = [ "other" ]; }
          { macKeychain = true; } { mode = "managed"; macKeychain = "true"; }
        ] && (pkgs.stdenv.hostPlatform.isDarwin || fails { mode = "managed"; macKeychain = true; });
      };
    in { mac = test "aarch64-darwin"; linux = test "x86_64-linux"; }
    """
    return json.loads(subprocess.check_output(
        ["nix", "eval", "--impure", "--json", "--expr", expr],
        cwd=Path(__file__).resolve().parents[2], text=True,
    ))


def check(profiles, platform, temporary):
    root = temporary / "config"
    conf = temporary / "fragment"
    # Include before general settings, as in an existing user-owned config.
    root.write_text(f'Include "{conf}"\nHost *\n  ServerAliveInterval 9\n  IdentityFile ~/.ssh/example\n')
    def inspect(host):
        text = subprocess.check_output(
            ["ssh", "-G", "-F", root, host, "true"], text=True, stdin=subprocess.DEVNULL,
        )
        return dict(line.split(" ", 1) for line in text.splitlines() if " " in line)

    desired = ".config/setup/templates/ssh_config"
    fragment = ".ssh/config.d/50-workstation.conf"
    assert profiles["rejected"] and not profiles["empty"]
    assert set(profiles["preview"]) == {desired}
    assert profiles["fragment"] == {desired: profiles["preview"][desired],
                                    fragment: profiles["preview"][desired]}
    assert profiles["managed"][".ssh/config"] == f"Include ~/{fragment}\n"
    assert profiles["managed"][fragment] == profiles["managed"][desired]
    conf.write_text("")
    unrelated = inspect("other")
    for variant in ["preview", "fragment", "managed", "isolated"]:
        text = profiles[variant][desired]
        assert "HostName" not in text and "HostKeyAlias" not in text
        assert set(word for line in text.splitlines() if line.startswith("Host ")
                   for word in line.split()[1:]) == {"lab", "build", "*"}
        conf.write_text(text)
        assert inspect("other") == unrelated
        for host in ["lab", "build"]:
            effective = inspect(host)
            assert effective["hostname"] == host
            assert effective["identityfile"] == unrelated["identityfile"]
            assert effective["serveraliveinterval"] == "30"
            assert effective["serveralivecountmax"] == "4"
            assert effective["connecttimeout"] == "10"
            assert effective["stricthostkeychecking"] in ("yes", "true")
            assert effective["forwardagent"] == effective["forwardx11"] == "no"
            assert effective["requesttty"] == "auto"
            assert not {"remotecommand", "proxycommand", "proxyjump"} & effective.keys()
            if variant == "isolated":
                assert "controlpath" not in effective
            else:
                assert effective["controlmaster"] == "auto"
                assert effective["controlpersist"] == "600"
            if variant == "managed" and host == "lab":
                expected = ("Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
                            if platform == "mac" else ".1password/agent.sock")
                assert effective["identityagent"].endswith(expected)
            else:
                assert "identityagent" not in effective

    if platform == "mac":
        # Parse the generated root and fragment in isolation, even on Linux.
        keychain = profiles["keychain"]
        conf.write_text(keychain[fragment])
        entry = keychain[".ssh/config"]
        assert entry.index("IgnoreUnknown UseKeychain") < entry.index("UseKeychain yes")
        root.write_text(entry.replace(f"~/{fragment}", f'"{conf}"'))
        assert inspect("build")["addkeystoagent"] in {"yes", "true"}
        assert inspect("lab")["addkeystoagent"] in {"no", "false"}
        assert "identityagent" not in inspect("other")
        assert inspect("other")["hostname"] == "other"
        assert inspect("other")["forwardagent"] == "no"


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as root:
        for platform, profiles in render().items():
            check(profiles, platform, Path(root))
            print(f"{platform}: direct names, timeouts, scoped identity and opt-out passed")
