# The Julia extension bundles a matching server project and its dependencies.
# Reuse its Nixpkgs pin while sourcing the archive directly from the publisher.
{ pkgs, julia ? pkgs.julia-bin }:
let
  extension = pkgs.vscode-extensions.julialang.language-julia.overrideAttrs (old: {
    src = pkgs.fetchurl {
      inherit (old.src) name;
      url = "https://github.com/julia-vscode/julia-vscode/releases/download/v${old.version}/language-julia-${old.version}.vsix";
      hash = old.src.outputHash;
    };
  });
  series = pkgs.lib.versions.majorMinor julia.version;
  scripts = "${extension}/share/vscode/extensions/${extension.vscodeExtUniqueId}/scripts";
  project = "${scripts}/environments/languageserver/v${series}";
  # Build portable images once. Keep the writable user depot first at runtime
  # so the server can still resolve the workspace and cache local symbols.
  cache = pkgs.runCommand "julia-language-server-cache-${extension.version}" {} ''
    test -r ${project}/Manifest.toml
    export HOME="$TMPDIR/home" JULIA_DEPOT_PATH="$TMPDIR/depot:"
    export JULIA_LOAD_PATH=@:@stdlib JULIA_PKG_OFFLINE=true
    export JULIA_CPU_TARGET=generic JULIA_IMAGE_THREADS=1 JULIA_NUM_PRECOMPILE_TASKS=1
    export JULIA_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1
    mkdir -p "$HOME" "$out"
    ${julia}/bin/julia --startup-file=no --history-file=no --project=${project} \
      -e 'using LanguageServer; @show pkgversion(LanguageServer)'
    mv "$TMPDIR/depot/compiled" "$out/"
  '';
in
pkgs.writeShellApplication {
  name = "julia-language-server";
  passthru = {
    inherit (extension) version;
    workstationReference = extension;
  };
  meta = {
    description = "Julia language server from the pinned Julia extension";
    homepage = "https://github.com/julia-vscode/LanguageServer.jl";
    license = pkgs.lib.licenses.mit;
  };
  text = ''
    export JULIA_DEPOT_PATH="''${JULIA_DEPOT_PATH-}:${cache}"
    export JULIA_LOAD_PATH=@:@stdlib JULIA_PKG_OFFLINE=true
    exec ${julia}/bin/julia --startup-file=no --history-file=no --project=${project} \
      -e 'using LanguageServer; runserver()' -- "$@"
  '';
}
