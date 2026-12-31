{ pkgs, enable ? [ ] }:
let
  lib = pkgs.lib;
  system = pkgs.stdenv.hostPlatform.system;
  supported = [ "aarch64-darwin" "x86_64-linux" ];
  sources = {
    kimi = {
      version = "2.12.0";
      licenseFile = pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/MoonshotAI/kimi-code/e5169a94aaa857c4c0267cef7597ba9b494e8586/LICENSE";
        sha256 = "23cc68e17992e0b512ae2e80afc5787d7d8e0fbfbdb4fff54ec0245508fa400e";
      };
      targets = {
        aarch64-darwin = { target = "darwin-arm64"; hash = "91671eeb96fc967b845aa7b9b6ce5b4d152679fbbaba3b12fc7a84e6b15f5740"; };
        x86_64-linux = { target = "linux-x64"; hash = "0e835a435cf01a6c34b7f60f022801a9ca7bda5f139e45ed9dd281f916b1d56e"; };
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
        install -Dm644 ${source.licenseFile} "$out/share/licenses/kimi-code/LICENSE"
        wrapProgram "$out/bin/kimi" --set KIMI_CODE_NO_AUTO_UPDATE 1
      '' else ''
        mkdir -p "$out"
        tar -xzf "$src" -C "$out"
      '';
      meta = {
        description = if isKimi then "Kimi Code CLI" else "Devin CLI";
        homepage = if isKimi then "https://github.com/MoonshotAI/kimi-code" else "https://docs.devin.ai/cli";
        license = if isKimi then lib.licenses.mit else lib.licenses.unfree;
        sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
        platforms = supported;
        mainProgram = name;
      };
    };
  invalid = builtins.filter (name: !(builtins.hasAttr name sources)) enable;
in
if invalid != [ ] then throw "Unknown optional harness package(s): ${builtins.concatStringsSep ", " invalid}"
else if enable != [ ] && !(builtins.elem system supported) then throw "Optional harness packages are unsupported on ${system}"
else map package (lib.unique enable)
