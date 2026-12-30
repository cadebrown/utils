# Pin both the platform binary and its matching upstream reference.
{ pkgs }:
let
  inherit (pkgs) lib;
  inherit (pkgs.stdenv.hostPlatform) system isLinux;
  targets = {
    aarch64-darwin = "aarch64-apple-darwin";
    x86_64-linux = "x86_64-unknown-linux-gnu";
  };
  target = targets.${system};
  release = { name, owner, version, hashes, license, packed, description }:
    let
      homepage = "https://github.com/${owner}/${name}";
      vendorFile = file: sha256: pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/${owner}/${name}/v${version}/${file}";
        inherit sha256;
      };
    in pkgs.stdenvNoCC.mkDerivation {
      pname = name;
      inherit version;
      src = pkgs.fetchurl {
        url = "${homepage}/releases/download/v${version}/${name}-${target}" + lib.optionalString packed ".tar.xz";
        sha256 = hashes.${system};
      };
      dontUnpack = !packed;
      dontStrip = true;
      nativeBuildInputs = lib.optional isLinux pkgs.autoPatchelfHook;
      buildInputs = lib.optionals isLinux [ pkgs.stdenv.cc.cc.lib pkgs.openssl ];
      installPhase = ''
        runHook preInstall
        docs="$out/share/doc/${name}"
        mkdir -p "$docs" "$out/bin"
      '' + (if packed then ''
        install -m755 ${name} "$out/bin/"
        install -m644 README.md CHANGELOG.md LICENSE-* "$docs/"
      '' else ''
        install -m755 "$src" "$out/bin/${name}"
        install -m644 ${vendorFile "README.md" "7e91e50873eb41fb6b8450f4d1795711ce1d574641639a34588bdede57b9219e"} "$docs/README.md"
        install -m644 ${vendorFile "LICENSE" "ecdb63b737f207171df2d744c082529e1fd6f663bc30a3552714ac0488243b12"} "$docs/LICENSE"
      '') + ''
        runHook postInstall
      '';
      doInstallCheck = true;
      installCheckPhase = ''
        runHook preInstallCheck
        export HOME="$TMPDIR"
        "$out/bin/${name}" --version | grep -F '${version}'
        test -s "$out/share/doc/${name}/README.md"
        runHook postInstallCheck
      '';
      meta = {
        inherit description homepage license;
        platforms = builtins.attrNames targets;
        mainProgram = name;
        sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
      };
    };
in
lib.optionals (builtins.hasAttr system targets) [
  (release {
    name = "rust-docs-mcp";
    owner = "snowmead";
    version = "1.3.0";
    description = "Search versioned Rust items and inspect crate source over stdio";
    license = lib.licenses.mit;
    packed = false;
    hashes = {
      aarch64-darwin = "79e367ae0bb3786e64e11b43b6e86da695d3ca82577a5a44e737340f4c21aa4d";
      x86_64-linux = "3829d598fac8b7768527b427c949f59ec994baf25ae6f6905204141552364e6a";
    };
  })
  (release {
    name = "cratesio-mcp";
    owner = "joshrotenberg";
    version = "0.7.0";
    description = "Query Rust crate releases, dependencies and reference material";
    license = with lib.licenses; [ mit asl20 ];
    packed = true;
    hashes = {
      aarch64-darwin = "d7dc3e346ec1d9ab0969d82785b647aa02ee3d214d5932ed8fcd87e59c19575d";
      x86_64-linux = "276ba99de346266dadbf32ca0a4154032c3bb1944d6246a38ef0ee72cb639f92";
    };
  })
]
