# The CLI owns updates. QMD's DB-only MCP path reads existing collection
# metadata without syncing a YAML file, its hooks or custom model endpoints.
{ lib, executable, env, path, empty, index, address, port }:
''
  set -eu
  umask 077
  cd -- "$HOME"
  db="$HOME/.cache/qmd/"${lib.escapeShellArg "${index}.sqlite"}
  # A new account may not have restored or configured this index yet.
  if [ ! -f "$db" ] || [ ! -s "$db" ]; then exit 0; fi
  exec ${lib.escapeShellArg env} -i HOME="$HOME" PATH=${lib.escapeShellArg path} \
    INDEX_PATH="$db" QMD_CONFIG_DIR=${lib.escapeShellArg (toString empty)} \
    ${lib.escapeShellArgs [ executable "--index" index "mcp" "--http" "--host" address "--port" (toString port) ]}
''
