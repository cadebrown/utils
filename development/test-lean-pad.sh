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
    *' init '*)
        [ "$MATHLIB_NO_CACHE_ON_UPDATE" = 1 ] || exit 70
        [ "$FAIL_AT" != download ] || exit 71
        echo "${1#+}" > lean-toolchain
        [ "$FAIL_AT" != partial ] || exit 72
        touch lakefile.toml
        ;;
    *' exe cache get')
        [ "$MATHLIB_NO_CACHE_ON_UPDATE" = caller ] || exit 73
        [ "$FAIL_AT" != cache ] || exit 74
        ;;
    *) cat ;;
esac
FAKE
cp bin/lake bin/lean
chmod +x bin/lake bin/lean
export PATH="$temp/bin:$PATH"
export MATHLIB_NO_CACHE_ON_UPDATE=caller
if "$pad" --scratch </dev/null 2>/dev/null; then exit 1; fi
for bad in stable v4.37 'leanprover/lean4:v4oops' 'leanprover/lean4:v4..1' \
    'leanprover/lean4:v4.37.1.1' 'leanprover/lean4:v4.37.1-rc' 'leanprover/lean4:v4.37.1/foo'; do
    rc=0
    "$pad" init "$bad" >/dev/null 2>&1 || rc=$?
    [ "$rc" = 2 ] && [ ! -e "$LEAN_PAD_DIR" ] || exit 1
done
pin=leanprover/lean4:v4.37.1
rc=0
FAIL_AT=download "$pad" init "$pin" >/dev/null 2>&1 || rc=$?
[ "$rc" = 71 ] && [ ! -e "$LEAN_PAD_DIR" ] || exit 1
[ "$("$pad" init "$pin" </dev/null)" = "$LEAN_PAD_DIR|+$pin init Scratch math-lax
$LEAN_PAD_DIR|+$pin exe cache get" ]
if "$pad" init "$pin" 2>/dev/null; then exit 1; fi
mkdir "$temp/preexisting"
if LEAN_PAD_DIR="$temp/preexisting" "$pad" init "$pin" >/dev/null 2>&1; then exit 1; fi
[ -d "$temp/preexisting" ]
rc=0
LEAN_PAD_DIR="$temp/partial" FAIL_AT=partial "$pad" init "$pin-rc1" >/dev/null 2>&1 || rc=$?
[ "$rc" = 72 ] && [ "$(cat partial/lean-toolchain)" = "$pin-rc1" ] || exit 1
rc=0
LEAN_PAD_DIR="$temp/cached" FAIL_AT=cache "$pad" init "$pin" >/dev/null 2>failure || rc=$?
[ "$rc" = 74 ] && [ -f cached/lakefile.toml ] || exit 1
grep -Fq "Retry lake +$pin exe cache get" failure
cd project/src
[ "$(echo '#check Nat' | "$pad")" = "$LEAN_PAD_DIR|env lean --stdin
#check Nat" ]
touch ../lean-toolchain
[ "$("$pad" </dev/null)" = "$temp/project|--stdin" ]
touch ../lakefile.lean
[ "$("$pad" </dev/null)" = "$temp/project|env lean --stdin" ]
[ "$("$pad" --scratch </dev/null)" = "$LEAN_PAD_DIR|env lean --stdin" ]
