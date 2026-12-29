{ lib, executable, env, path, history }:
''
  set -eu
  umask 077
  test -r "$HOME/.memex/config.toml"
  exec ${lib.escapeShellArg env} -i HOME="$HOME" PATH=${lib.escapeShellArg path} \
    ${lib.escapeShellArgs (history.environment ++ [ executable ] ++ history.args)}
''
