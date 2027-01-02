{ pkgs, enable ? [ ] }:
let
  lib = pkgs.lib;
  system = pkgs.stdenv.hostPlatform.system;
  version = "2.12.0";
  licenseFile = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/MoonshotAI/kimi-code/e5169a94aaa857c4c0267cef7597ba9b494e8586/LICENSE";
    sha256 = "23cc68e17992e0b512ae2e80afc5787d7d8e0fbfbdb4fff54ec0245508fa400e";
  };
  targets = {
    aarch64-darwin = { target = "darwin-arm64"; hash = "91671eeb96fc967b845aa7b9b6ce5b4d152679fbbaba3b12fc7a84e6b15f5740"; };
    x86_64-linux = { target = "linux-x64"; hash = "0e835a435cf01a6c34b7f60f022801a9ca7bda5f139e45ed9dd281f916b1d56e"; };
  };
  supported = builtins.attrNames targets;
  target = targets.${system};
  kimi = pkgs.stdenvNoCC.mkDerivation {
    pname = "kimi-code";
    inherit version;
    src = pkgs.fetchurl {
      url = "https://code.kimi.ai/kimi-code/binaries/${version}/kimi-code-${target.target}";
      sha256 = target.hash;
    };
    nativeBuildInputs = lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.autoPatchelfHook ]
      ++ [ pkgs.makeWrapper ];
    buildInputs = lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.stdenv.cc.cc.lib ];
    dontUnpack = true;
    dontStrip = true;
    installPhase = ''
      install -Dm755 "$src" "$out/bin/kimi"
      install -Dm644 ${licenseFile} "$out/share/licenses/kimi-code/LICENSE"
      wrapProgram "$out/bin/kimi" --set KIMI_CODE_NO_AUTO_UPDATE 1
    '';
    meta = {
      description = "Kimi Code CLI";
      homepage = "https://github.com/MoonshotAI/kimi-code";
      license = lib.licenses.mit;
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
      platforms = supported;
      mainProgram = "kimi";
    };
  };
  invalid = builtins.filter (name: name != "kimi") enable;
in
if invalid != [ ] then throw "Unknown optional harness package(s): ${builtins.concatStringsSep ", " invalid}"
else if enable == [ ] then [ ]
else if !(builtins.elem system supported) then throw "Optional harness packages are unsupported on ${system}"
else [ kimi ]
