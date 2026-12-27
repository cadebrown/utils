#!/bin/sh
set -eu
pad="$(cd "$(dirname "$0")" && pwd)/lean-pad"
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
export LEAN_PAD_DIR="$temp/scratch with spaces"
mkdir -p "$temp/project/src" "$temp/bin"
cd "$temp"
cat > bin/lake <<'FAKE'
#!/bin/sh
printf '%s|%s\n' "$PWD" "$*"
case "$*" in
    *' init '*) touch lean-toolchain lakefile.toml ;;
    *) cat ;;
esac
FAKE
cp bin/lake bin/lean
chmod +x bin/lake bin/lean
export PATH="$temp/bin:$PATH"
if "$pad" --scratch </dev/null 2>/dev/null; then exit 1; fi
if "$pad" init stable 2>/dev/null; then exit 1; fi
pin=leanprover/lean4:v4.30.0
[ "$("$pad" init "$pin" </dev/null)" = "$LEAN_PAD_DIR|+$pin init Scratch math-lax
$LEAN_PAD_DIR|exe cache get" ]
if "$pad" init "$pin" 2>/dev/null; then exit 1; fi
cd project/src
[ "$(echo '#check Nat' | "$pad")" = "$LEAN_PAD_DIR|env lean --stdin
#check Nat" ]
touch ../lean-toolchain
[ "$("$pad" </dev/null)" = "$temp/project|--stdin" ]
touch ../lakefile.lean
[ "$("$pad" </dev/null)" = "$temp/project|env lean --stdin" ]
[ "$("$pad" --scratch </dev/null)" = "$LEAN_PAD_DIR|env lean --stdin" ]
