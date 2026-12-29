{ pkgs, enable ? [ ] }:
let
  lib = pkgs.lib;
  system = pkgs.stdenv.hostPlatform.system;
  supported = [ "aarch64-darwin" "x86_64-linux" ];
  sources = {
    kimi = {
      version = "2.10.2";
      targets = {
        aarch64-darwin = { target = "darwin-arm64"; hash = "a4943f39c3502e64d07c891dfe975d1123755b7c3ca8919d62ed84744b2fe177"; };
        x86_64-linux = { target = "linux-x64"; hash = "2eff4b558cf7dea968f4e86ccb16101bd109d97b93943f90173ff8d2ea2312c4"; };
      };
    };
    devin = {
      version = "3000.18.13";
      targets = {
        aarch64-darwin = { target = "aarch64-apple-darwin"; hash = "c917e3f7e070fa4166ef56caef1797e8298e40003c747079a639c97dbb26440a"; };
        x86_64-linux = { target = "x86_64-unknown-linux"; hash = "1edcb419fd3b1327624c2458d7d08db653a7619a6b57831076a7fe6c89f3589d"; };
      };
    };
  };
  package = name:
    let
      source = sources.${name};
      target = source.targets.${system};
      isKimi = name == "kimi";
      filename = if isKimi then "kimi-code-${target.target}" else "devin-${source.version}-${target.target}.tar.gz";
      base = if isKimi then "https://code.kimi.ai/kimi-code/binaries/${source.version}" else "https://static.devin.ai/cli/${source.version}";
    in pkgs.stdenvNoCC.mkDerivation {
      pname = if isKimi then "kimi-code" else "devin-cli";
      inherit (source) version;
      src = pkgs.fetchurl { url = "${base}/${filename}"; sha256 = target.hash; };
      nativeBuildInputs = lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.autoPatchelfHook ]
        ++ lib.optionals isKimi [ pkgs.makeWrapper ];
      buildInputs = lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.stdenv.cc.cc.lib ];
      dontUnpack = true;
      dontStrip = true;
      installPhase = if isKimi then ''
        install -Dm755 "$src" "$out/bin/kimi"
        wrapProgram "$out/bin/kimi" --set KIMI_CODE_NO_AUTO_UPDATE 1
      '' else ''
        mkdir -p "$out"
        tar -xzf "$src" -C "$out"
      '';
      meta = {
        description = if isKimi then "Kimi Code CLI" else "Devin CLI";
        homepage = if isKimi then "https://github.com/MoonshotAI/kimi-code" else "https://docs.devin.ai/cli";
        license = if isKimi then lib.licenses.mit else lib.licenses.unfree;
        platforms = supported;
        mainProgram = name;
      };
    };
  invalid = builtins.filter (name: !(builtins.hasAttr name sources)) enable;
in
if invalid != [ ] then throw "Unknown optional harness package(s): ${builtins.concatStringsSep ", " invalid}"
else if enable != [ ] && !(builtins.elem system supported) then throw "Optional harness packages are unsupported on ${system}"
else map package (lib.unique enable)
