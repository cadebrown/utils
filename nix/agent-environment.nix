# Export only reproducible workstation defaults. Never copy a login session,
# its display/session sockets, variables from a project or credentials.
{ lib, sessionVariables }:
let
  keys = [
    "CC" "CXX" "CMAKE_EXPORT_COMPILE_COMMANDS" "LIBCLANG_PATH"
    "LLVM_CONFIG" "LLVM_DIR" "MLIR_DIR" "SCCACHE_CONF" "RUSTC_WRAPPER"
    "CARGO_HOME" "RUSTUP_HOME" "CARGO_TARGET_AARCH64_APPLE_DARWIN_LINKER"
    "CARGO_TARGET_X86_64_UNKNOWN_LINUX_GNU_LINKER"
    "AGY_CLI_DISABLE_AUTO_UPDATE" "COPILOT_AUTO_UPDATE" "DISABLE_AUTOUPDATER"
    "OPENCODE_DISABLE_AUTOUPDATE" "GEMINI_CLI_DISABLE_AUTO_UPDATE" "PI_OFFLINE"
    "SETUP_DELEGATE_AUTONOMOUS"
  ];
  variables = lib.filterAttrs (key: _: builtins.elem key keys) sessionVariables;
  # Non-login commands do not source .zprofile. Keep SSH protocol output
  # silent and preserve explicit values passed by the project or caller.
  export = key: value: "if (( ! ${"$"}{+${key}} )); then export ${key}=${lib.escapeShellArg (toString value)}; fi";
in {
  inherit variables;
  ssh = ''
    if [[ -n ''${SSH_CONNECTION:-} && ! -o login ]]; then
      ${lib.concatStringsSep "\n  " (lib.mapAttrsToList export variables)}
    fi
  '';
}
