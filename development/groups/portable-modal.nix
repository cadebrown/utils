# The older client pins setuptools < 84. This release supports the locked
# setuptools 84.2.1 and synchronicity 0.12.7 without changing Python globally.
{ pkgs }:
let
  inherit (pkgs) lib;
  python = pkgs.python3Packages;
  version = "1.7.1";
  client = python.modal.overridePythonAttrs (old: {
    inherit version;
    src = pkgs.fetchFromGitHub {
      owner = "modal-labs";
      repo = "modal-client";
      tag = "py/v${version}";
      hash = "sha256-M1UKp11S9oazCaMOzgFrdP17gze2k2ZwGGOs/bmMMik=";
    };
    # These tests use PyJWT's crypto extra. The archive also contains an
    # independent synchronicity2 project with a different test package.
    nativeCheckInputs = old.nativeCheckInputs ++ [ python.cryptography ];
    enabledTestPaths = [ "test" ];
    # Python 3.14 resolves deferred list annotations to each class's list
    # method. Use the built-in type for the new GPU and workspace signatures.
    postPatch = ''
      substituteInPlace modal/sandbox/_sandbox.py \
        --replace-fail 'import json' 'import builtins, json' \
        --replace-fail 'gpu: str | list[str] | None' 'gpu: str | builtins.list[str] | None'
      substituteInPlace modal/_workspace.py \
        --replace-fail '-> list[ServiceUserInfo]:' '-> builtins.list[ServiceUserInfo]:'
      patchShebangs protoc_plugin/plugin.py
      inv protoc
      inv type-stubs --verbose
    '';
  } // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
    # The Linux build sandbox has no host zoneinfo. The stats test switches
    # to Etc/GMT+4 and checks that a local 08:00 converts to 12:00 UTC.
    preCheck = (old.preCheck or "") + ''
      export TZDIR="${pkgs.tzdata}/share/zoneinfo"
    '';
  });
in
if lib.versionAtLeast pkgs.modal.version version then pkgs.modal else python.toPythonApplication client
