# Included in a Nix writeShellApplication with jq. Reuse the exact same
# catalog for the offline listing, an explicit fetch and post-install checks.
usage() {
  echo 'usage: workstation-mac-apps list | json | check NAME [APP] | verify NAME ARCHIVE | installer NAME PATH | fetch NAME NEW_DIRECTORY' >&2
  exit 2
}
fail() { echo "workstation-mac-apps: $*" >&2; exit 1; }
case "${1-}" in
  list) [[ $# -eq 1 ]] || usage
    exec jq -r 'to_entries[] | [.key, .value.version, .value.format, .value.name] | @tsv' "$manifest" ;;
  json) [[ $# -eq 1 ]] || usage; exec jq . "$manifest" ;;
  check) [[ $# -eq 2 || $# -eq 3 ]] || usage ;;
  verify|fetch|installer) [[ $# -eq 3 ]] || usage ;;
  *) usage ;;
esac
key=$2
entry=$(jq -ce --arg key "$key" '.[$key] // empty' "$manifest") || usage
field() { jq -er --arg key "$1" '.[$key]' <<<"$entry"; }
version=$(field version)
publisher=$(field team)
bundle=$(field id)
name=$(field name)
digest=$(field sha256)
verify_bundle() {
  local app=$1 id=$2
  [[ $app == /* && $app == *.app && -d $app && ! -L $app ]] || fail "missing or linked app for $key"
  plist="$app/Contents/Info.plist"
  [[ -f $plist && ! -L $plist ]] || fail 'missing or linked Info.plist'
  /usr/bin/codesign --verify --strict --deep --all-architectures \
    -R="anchor apple generic and identifier \"$id\" and certificate leaf[subject.OU] = \"$publisher\" and certificate 1[field.1.2.840.113635.100.6.2.6] exists" "$app"
  [[ $(read_info CFBundleIdentifier) == "$id" ]] || fail "unexpected bundle identifier for $key"
}
read_info() { /usr/bin/plutil -extract "$1" raw -o - "$plist"; }
verify_archive() {
  [[ -f $1 && ! -L $1 ]] || fail "expected a regular archive"
  local hash
  hash=$(/usr/bin/shasum -a 256 < "$1")
  [[ ${hash%% *} == "$digest" ]] || fail "archive hash mismatch for $key"
}
case "$1" in
  verify)
    verify_archive "$3"
    echo "Matched the pinned $key archive. Verify the installed app with check."
    ;;
  installer)
    if id=$(field installerId); then
      verify_bundle "$3" "$id"
      [[ $(read_info CFBundleShortVersionString) == "$version" ]] || fail 'installer version mismatch'
    elif pkg=$(field pkg); then
      [[ $3 == /* && ${3##*/} == "$pkg" && -f $3 && ! -L $3 ]] || fail 'select the expected installer package'
      if hash=$(field pkgHash); then
        digest=$hash
        verify_archive "$3"
      elif [[ $(field format) == pkg ]]; then
        verify_archive "$3"
      fi
      report=$(LC_ALL=C /usr/sbin/pkgutil --check-signature "$3")
      grep -Eq "^[[:space:]]*1\\. Developer ID Installer: .+ \\($publisher\\)$" <<<"$report" || fail 'unexpected installer publisher'
      grep -Fq 'Notarization: trusted by the Apple notary service' <<<"$report" || fail 'installer notarization not confirmed'
    else
      fail 'use check for the application inside this archive'
    fi
    echo "Verified $key installer signer. Check the outer archive separately before installation."
    ;;
  fetch)
    [[ $EUID -ne 0 ]] || fail 'stage as a regular user'
    [[ $3 == /* && ! -e $3 && ! -L $3 ]] || fail 'choose a new absolute directory'
    umask 077
    # This is the only network action. No login or update check on startup.
    source=$(nix store prefetch-file --json --expected-hash "$digest" "$(field url)" | jq -er .storePath)
    [[ $source == /nix/store/* ]] || fail 'unexpected archive location'
    verify_archive "$source"
    /bin/mkdir -m 700 "$3"
    output="$3/$key.$(field format)"
    if [[ $(field format) == pkg ]]; then output="$3/$(field pkg)"; fi
    /bin/cp "$source" "$output"
    verify_archive "$output"
    printf '%s\n' "$output"
    ;;
  check)
    path=${3:-"/Applications/$name.app"}
    verify_bundle "$path" "$bundle"
    if [[ $(jq -r '.bootstrapOnly // false' <<<"$entry") == true ]]; then
      printf '%s: signed bootstrap build %s. Content versions remain vendor-owned.\n' "$key" "$(read_info CFBundleVersion)"
      exit 0
    fi
    observed=$(read_info CFBundleShortVersionString)
    if [[ -n $(jq -r '.buildPrefix // empty' <<<"$entry") ]]; then
      [[ $observed == "$version" || $observed == "$(field shortVersion)" ]] || fail "$key version differs"
      marker="${path%/*}/resource/build.txt"
      [[ -f $marker && ! -L $marker && $(/usr/bin/head -c 80 "$marker") == "$(field buildPrefix)"* ]] || fail "verify $key patch metadata"
    else
      expected=$(jq -r '.shortVersion // .version' <<<"$entry")
      [[ $observed == "$expected" ]] || fail "$key version differs. Expected $expected, found $observed"
    fi
    build=$(jq -r '.build // empty' <<<"$entry")
    [[ -z $build || $(read_info CFBundleVersion) == "$build" ]] || fail "build differs for $key"
    echo "$key $version: version, bundle and nested signatures match"
    ;;
esac
