# Explicit capability selection. No provisioned account, token or secret
# reference enters the derivation. Keep the original executable for native
# sign-in, command completion, and caller-supplied credentials.
{ pkgs, clients, setup ? import ../nix/cli.nix { inherit pkgs; } }:
let
  inherit (pkgs) lib;
  supported = { cf = "cloudflare-api"; wrangler = "cloudflare-api"; glab = "gitlab-api"; };
  wrap = name:
    let
      original = pkgs.${name};
      launch = pkgs.writeShellScript "managed-${name}" ''
        set -eu
        client=${lib.escapeShellArg name}
        native=${original}/bin/${name}
        setup=${lib.getExe setup}
        route=${supported.${name}}
        ${builtins.readFile ./machine-client.sh}
      '';
    in pkgs.symlinkJoin {
      name = original.name;
      paths = [ original ];
      inherit (original) pname version meta;
      passthru.workstationReference = original;
      postBuild = ''
        test -x "$out/bin/${name}"
        ln -sf "${launch}" "$out/bin/${name}"
        ${lib.optionalString (name == "cf") ''
          test -x "$out/bin/cloudflare"
          ln -sf cf "$out/bin/cloudflare"
        ''}
      '';
    };
in
assert lib.assertMsg (builtins.isList clients && lib.all (n: builtins.isString n && supported ? ${n}) clients)
  "Unsupported machine credential client";
lib.genAttrs clients wrap
