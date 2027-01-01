# Host entries only tune the client. The network resolves the original name.
{ pkgs, hosts ? [], mode ? "preview", onePasswordHosts ? [], share ? true, macKeychain ? false
, controlPersistSecondsByHost ? {}
}:
let
  inherit (builtins) all concatStringsSep elem isBool isList isString match;
  inherit (pkgs) lib;
  valid = name: isString name && match "[a-z0-9][a-z0-9._-]{0,62}" name != null;
  socket = if pkgs.stdenv.hostPlatform.isDarwin
    then "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
    else "~/.1password/agent.sock";
  defaults = lib.filter (s: s != "" && !lib.hasPrefix "#" s)
    (lib.splitString "\n" (builtins.readFile ../ssh.conf));
  block = names: lines: "Host ${concatStringsSep " " names}\n" + lib.concatMapStrings (s: "    ${s}\n") lines;
  entry = "Include ~/.ssh/config.d/50-workstation.conf\n" + lib.optionalString macKeychain (block [ "*" ] [
    "IgnoreUnknown UseKeychain"
    "UseKeychain yes"
    "AddKeysToAgent yes"
    "HashKnownHosts yes"
    "ForwardAgent no"
  ]);
  # OpenSSH uses the first matching value. Emit per-peer settings before the defaults.
  peer = name: block [ name ] (
    lib.optionals (elem name onePasswordHosts) (
      [ "IdentityAgent \"${socket}\"" ] ++ lib.optional macKeychain "AddKeysToAgent no"
    ) ++ lib.optional (controlPersistSecondsByHost ? ${name})
      "ControlPersist ${toString controlPersistSecondsByHost.${name}}"
  );
  overrides = lib.unique (onePasswordHosts ++ builtins.attrNames controlPersistSecondsByHost);
  policy = lib.concatMapStrings peer overrides + block hosts ([
    "StrictHostKeyChecking yes"
    "HashKnownHosts yes"
  ] ++ defaults ++ (if share then [
    "ControlMaster auto" "ControlPersist 600" "ControlPath ~/.ssh/cm-%C"
  ] else [
    "ControlMaster no" "ControlPath none"
  ])) + "Host *\n";
in
assert isList hosts && all valid hosts && lib.unique hosts == hosts;
assert isList onePasswordHosts && all (n: elem n hosts) onePasswordHosts
  && lib.unique onePasswordHosts == onePasswordHosts;
assert isBool share && elem mode [ "preview" "fragment" "managed" ];
assert builtins.isAttrs controlPersistSecondsByHost && lib.all (name:
  let seconds = controlPersistSecondsByHost.${name};
  in share && elem name hosts && builtins.isInt seconds && seconds > 0 && seconds <= 2147483647
) (builtins.attrNames controlPersistSecondsByHost);
assert isBool macKeychain && (!macKeychain || (mode == "managed" && pkgs.stdenv.hostPlatform.isDarwin));
assert mode != "preview" -> hosts != [];
{
  files = lib.optionalAttrs (hosts != []) ({
    ".config/setup/templates/ssh_config" = policy;
  } // lib.optionalAttrs (mode != "preview") {
    ".ssh/config.d/50-workstation.conf" = policy;
  } // lib.optionalAttrs (mode == "managed") {
    # Existing user configs must be reconciled before Home Manager can adopt them.
    ".ssh/config" = entry;
  });
}
