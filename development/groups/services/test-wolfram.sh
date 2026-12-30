#!/bin/sh
# Exercise the stdio boundary with an inert executable, without a license.
set -eu
here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
entry=${1:-"$here/wolfram-local-mcp"}
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export WOLFRAM_KERNEL="$tmp/Mock Engine"
cat > "$WOLFRAM_KERNEL" <<'KERNEL'
#!/bin/sh
set -eu
test "$#" -eq 4
test "$1" = -run
test "$2" = 'PacletSymbol["Wolfram/AgentTools","Wolfram`AgentTools`StartMCPServer"][]'
test "$3" = -noinit
test "$4" = -noprompt
test "$MCP_SERVER_NAME" = WolframLanguage
test "$SUBMIT_USAGE_DATA" = false
cat
KERNEL
chmod 700 "$WOLFRAM_KERNEL"
test "$(printf '%s' sample | "$entry")" = sample
for unavailable in "relative" "$tmp/missing"; do
  result=0
  WOLFRAM_KERNEL="$unavailable" "$entry" </dev/null > "$tmp/out" 2> "$tmp/error" || result=$?
  test "$result" -eq 69 && test ! -s "$tmp/out" && grep -q WOLFRAM_KERNEL "$tmp/error" || exit 1
done
echo 'Local Wolfram launcher preserved stdio, argument boundaries and failure policy'
