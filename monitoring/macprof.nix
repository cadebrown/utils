# Pin the CLI to its upstream skill. No import-from-derivation or capture.
{ pkgs }:
let
  pin = (import ../agents/upstream/catalog.nix).macprof;
in
assert pin.license == "MIT" && pin.directory == "pkgs/macprof";
pkgs.stdenvNoCC.mkDerivation {
  pname = "macprof";
  version = "0.1.0-${builtins.substring 0 8 pin.revision}";
  src = pkgs.fetchzip {
    name = "source";
    url = "${pin.origin}/archive/${pin.revision}.tar.gz";
    inherit (pin) hash;
  };
  dontBuild = true;
  installPhase = ''
    runHook preInstall
    install -Dm755 pkgs/macprof/macprof.py "$out/bin/macprof"
    substituteInPlace "$out/bin/macprof" \
      --replace-fail '#!/usr/bin/env python3' '#!${pkgs.python3}/bin/python3'
    install -Dm644 LICENSE.md "$out/share/licenses/macprof/LICENSE.md"
    install -Dm644 pkgs/macprof/README.md "$out/share/doc/macprof/README.md"
    runHook postInstall
  '';
  doInstallCheck = true;
  installCheckPhase = ''
    "$out/bin/macprof" --help | grep -q spindump
    ${pkgs.python3}/bin/python3 -IB - "$out/bin/macprof" <<'PY'
    import runpy, sys
    api = runpy.run_path(sys.argv[1])
    trace = ["Process:    Sample [123]", "Call graph:",
             "    7 Thread_42", "    + 7 render  (in Sample)", ""]
    result = list(api["fold_sample"](trace))
    assert len(result) == 1 and "render" in result[0][0] and result[0][1] == 7, result
    PY
  '';
  meta = {
    description = "Summarize macOS sampling and profiling reports";
    homepage = "${pin.origin}/tree/${pin.revision}/${pin.directory}";
    mainProgram = "macprof";
    license = pkgs.lib.licenses.mit;
    platforms = pkgs.lib.platforms.darwin;
  };
}
