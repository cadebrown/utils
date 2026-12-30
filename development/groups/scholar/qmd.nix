{ pkgs }:
let
  inherit (pkgs) lib;
  host = pkgs.stdenv.hostPlatform;
  version = "2.9.0";
  src = pkgs.fetchFromGitHub {
    owner = "tobi";
    repo = "qmd";
    tag = "v${version}";
    hash = "sha256-EMBy/6UJQhp0C/kTwnxc0eXnb4iDH6TEK/FaZH4fhRU=";
  };
  # Upstream publishes hashes of this exact Bun production tree in flake.nix.
  hashes = {
    aarch64-darwin = "sha256-qQHOGudhNNgQM10JHEWqz8lXG27g7F3bPReLQLpMRK0=";
    x86_64-linux = "sha256-kJxkCAZSLpOnocrhhV+8MK1m+U1WMtp0YGINCgZIts8=";
  };
  modules = pkgs.stdenvNoCC.mkDerivation {
    pname = "qmd-node-modules";
    inherit version src;
    nativeBuildInputs = [ pkgs.bun ];
    impureEnvVars = pkgs.lib.fetchers.proxyImpureEnvVars;
    buildPhase = ''
      export HOME="$TMPDIR"
      bun install --frozen-lockfile --production --ignore-scripts --backend copyfile --no-progress
    '';
    installPhase = ''
      mkdir -p "$out"
      cp -R node_modules "$out/"
    '';
    dontFixup = true;
    outputHashMode = "recursive";
    outputHash = hashes.${host.system};
  };
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "qmd";
  inherit version src;
  nativeBuildInputs = [ pkgs.makeWrapper ];
  dontBuild = true;
  # Bun uses its own SQLite binding. On Darwin, load the Nix SQLite library
  # instead of probing a separate package manager for extension support.
  postPatch = lib.optionalString host.isDarwin ''
    substituteInPlace src/db.ts \
      --replace-fail /opt/homebrew/opt/sqlite/lib/libsqlite3.dylib ${pkgs.sqlite.out}/lib/libsqlite3.dylib \
      --replace-fail /usr/local/opt/sqlite/lib/libsqlite3.dylib ${pkgs.sqlite.out}/lib/libsqlite3.dylib
  '';
  installPhase = ''
    mkdir -p "$out/libexec/qmd" "$out/bin"
    cp -R src skills package.json LICENSE "$out/libexec/qmd/"
    ln -s ${modules}/node_modules "$out/libexec/qmd/node_modules"
    makeWrapper ${pkgs.bun}/bin/bun "$out/bin/qmd" \
      --add-flags "--no-install --no-env-file $out/libexec/qmd/src/cli/qmd.ts" \
      ${lib.optionalString host.isLinux "--prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ pkgs.stdenv.cc.cc.lib ]}"} \
      ${lib.optionalString host.isDarwin "--set-default GGML_METAL_NO_RESIDENCY 1"}
  '';
  doInstallCheck = true;
  installCheckPhase = ''
    export HOME="$TMPDIR/home"
    mkdir -p "$HOME/notes"
    printf '# A garden\nAn amber dahlia.\n' > "$HOME/notes/garden.md"
    "$out/bin/qmd" collection add "$HOME/notes" --name sample
    "$out/bin/qmd" search dahlia -c sample --json | grep -F 'qmd://sample/garden.md'
  '';
  meta = {
    homepage = "https://github.com/tobi/qmd";
    license = lib.licenses.mit;
    platforms = builtins.attrNames hashes;
    mainProgram = "qmd";
  };
}
