# Fixed Marketplace releases and aliases for the pinned nixpkgs catalog.
{ pkgs }:
let
  inherit (pkgs) lib;
  marketplace = pkgs.vscode-utils.extensionFromVscodeMarketplace;
in
{
  # The lookup normalizes IDs to lowercase. Preserve the upstream publisher.
  "1password.op-vscode" = pkgs.vscode-extensions."1Password".op-vscode;
  "platformio.platformio-ide" = pkgs.vscode-extensions.platformio.platformio-vscode-ide;
  "tintinweb.graphviz-interactive-preview" = marketplace {
    publisher = "tintinweb";
    name = "graphviz-interactive-preview";
    version = "0.3.5";
    hash = "sha256-5A+RXGGVF/LY2IQ9jDvmS2/G6/T9BBqDPIx+7SXNeTo=";
    meta.license = lib.licenses.gpl3Only;
  };
  "llvm-vs-code-extensions.vscode-mlir" = marketplace {
    publisher = "llvm-vs-code-extensions";
    name = "vscode-mlir";
    version = "0.0.15";
    hash = "sha256-9+DfSN0PpV08M0TO06GjCyhBMSsvTZgTrjI6qEIHsZQ=";
    meta.license = lib.licenses.WITH lib.licenses.asl20 lib.licenses.llvm-exception;
  };
  "github.vscode-pull-request-github" = marketplace {
    publisher = "github";
    name = "vscode-pull-request-github";
    version = "0.188.0";
    hash = "sha256-YCDIGR+YolLZqCiA1Zc80emkwsifwiqWp439j750epQ=";
    meta.license = lib.licenses.mit;
  };
  "revng.llvm-ir" = marketplace {
    publisher = "revng";
    name = "llvm-ir";
    version = "1.0.5";
    hash = "sha256-zTLF/3Xc5QSzDTn6YLKrH4Rtk+XG17CK/GWhzj1IOC0=";
    meta.license = lib.licenses.mit;
  };
  "ms-playwright.playwright" = marketplace {
    publisher = "ms-playwright";
    name = "playwright";
    version = "1.1.19";
    hash = "sha256-N2U+KvmqslmjXSpHovIbT/iVbSV6JrTu1UsoiolW9/Y=";
    meta.license = lib.licenses.asl20;
  };
  "polymeilex.wgsl" = marketplace {
    publisher = "polymeilex";
    name = "wgsl";
    version = "0.1.17";
    hash = "sha256-vGqvVrr3wNG6HOJxOnJEohdrzlBYspysTLQvWuP0QIw=";
    meta.license = lib.licenses.mit;
  };
} // lib.optionalAttrs (builtins.elem pkgs.stdenv.hostPlatform.system [ "aarch64-darwin" "x86_64-linux" ]) {
  "sumneko.lua" = marketplace ({
    publisher = "sumneko";
    name = "lua";
    version = "3.19.4";
    postPatch = ''
      substituteInPlace client/out/src/languageserver.js \
        --replace-fail 'await fs.promises.chmod(command, "777");' ""
    '';
    postInstall = ''
      ln -sf ${pkgs.lua-language-server}/bin/lua-language-server \
        "$out/$installPrefix/server/bin/lua-language-server"
    '';
    meta.license = lib.licenses.mit;
  } // (if pkgs.stdenv.hostPlatform.system == "aarch64-darwin" then {
    arch = "darwin-arm64";
    hash = "sha256-zKXuaCIl2sQ0yVcclBq8G57BFyswRuQxVYVF/GQsxhw=";
  } else {
    arch = "linux-x64";
    hash = "sha256-zq/2ZlA2zz/KXcl/Pr5MttIAs7CwW7sUgMOEdh9YApA=";
  }));
} // lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
  "nvidia.nsight-vscode-edition" = marketplace {
    publisher = "nvidia";
    name = "nsight-vscode-edition";
    version = "2026.2.39292080";
    arch = "linux-x64";
    hash = "sha256-FHAYzc7CThmD1/Qtdf+7GTaVZEcn/IexCTBOkd5du9s=";
    meta = {
      license = [ lib.licenses.epl20 lib.licenses.mit ];
      platforms = [ "x86_64-linux" ];
    };
  };
}
