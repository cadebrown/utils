#!/bin/sh
# List public tool names without signing in or invoking a Workspace tool.
set -eu
if [ "$#" -ne 1 ]; then
  echo "usage: sh discover-workspace.sh SERVICE" >&2
  exit 2
fi
directory=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
endpoint=$(jq -er --arg name "$1" '.google[$name] // error("unknown Workspace service")' "$directory/mcp-endpoints.json")
response=$(curl -q --fail --silent --show-error --max-time 20 --proto '=https' \
  --header 'Content-Type: application/json' --header 'Accept: application/json, text/event-stream' \
  --data '{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}' "$endpoint")
printf '%s\n' "$response" | jq -er '
  if .id == 1 and (.result.tools | type == "array" and length > 0)
  then .result.tools[].name
  else error("tools/list returned no tools")
  end'
