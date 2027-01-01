# Included in a Nix writeShellApplication with jq. Reuse the exact same
# catalog for the offline listing, an explicit fetch and post-install checks.
usage() {
  echo 'usage: workstation-mac-apps list | json | paths NAME | prerequisites NAME | receipt NAME | check NAME [APP] | check-all | verify NAME ARCHIVE | installer NAME PATH | choices NAME PKG | fetch NAME NEW_DIRECTORY' >&2
  exit 2
}
fail() { echo "workstation-mac-apps: $*" >&2; exit 1; }
# Keep package receipt metadata separate from the product version. One
# receipt can cover many releases and an old optional plug-in can outlive one.
receipt_json() {
  local id=$1 data
  if data=$(/usr/sbin/pkgutil --pkg-info-plist "$id" 2>/dev/null | /usr/bin/plutil -convert json -o - -); then
    jq -c --arg id "$id" 'if .pkgid == $id and .volume == "/" then .["pkg-version"] else null end' <<<"$data"
  else
    echo null
  fi
}

# Use the same individual check for staged paths and inventory. A failed
# codesign does not interrupt checks of the other products.
inventory() {
  local key role path exists recorded actual build err paths
  while IFS= read -r key; do
    recorded=null
    if jq -e --arg k "$key" '.[$k].receipt' "$manifest" >/dev/null; then
      recorded=$("$0" receipt "$key") || [[ -n $recorded ]] || fail "cannot inspect $key receipt"
    fi
    paths=$("$0" paths "$key") || fail "cannot resolve $key paths"
    while IFS=$'\t' read -r role path; do
      exists=false
      actual=
      build=
      err=
      if [[ -e $path || -L $path ]]; then
        exists=true
        if [[ -d $path && ! -L $path && ! -L $path/Contents &&
              -f $path/Contents/Info.plist && ! -L $path/Contents/Info.plist ]]; then
          actual=$(/usr/bin/plutil -extract CFBundleShortVersionString raw -o - "$path/Contents/Info.plist" 2>/dev/null) || actual=
          build=$(/usr/bin/plutil -extract CFBundleVersion raw -o - "$path/Contents/Info.plist" 2>/dev/null) || build=
        fi
        if ! err=$("$0" check "$key" "$path" 2>&1); then
          err=${err:-"failed to verify $key"}
        else
          err=
        fi
      fi
      jq -cn --arg key "$key" --arg role "$role" --arg path "$path" --arg version "$actual" \
        --arg build "$build" --arg error "$err" --argjson exists "$exists" --argjson receipt "$recorded" \
        '{ $key, $role, $path, $exists, version: ([$version, $build] | map(select(length > 0)) | first),
          build: ($build | select(length > 0) // null),
          verified: ($exists and $error == ""), $receipt, $error }' || fail "cannot report $key"
    done <<<"$paths"
  done <<<"$1"
}
report() {
  local keys rows
  keys=$(jq -r --arg selected "${1-}" 'keys[] | select($selected == "" or . == $selected)' "$manifest") || fail 'cannot read manifest'
  if [[ -z $keys ]]; then echo '[]'; return; fi
  rows=$(inventory "$keys" | jq -s '
    group_by(.key) | map(
      (map(select(.role != "secondary" and .exists)) | length) as $found |
      map(.error = (
        if .error != "" then .error
        elif .role != "secondary" and $found == 0 then "missing installed app"
        elif .role != "secondary" and .exists and $found > 1 then "multiple installations"
        elif .receipt.ok == false and (.exists and .role == (.receipt.role // "primary")) then "missing or unexpected package receipt"
        else "" end
      ) | .ok = (.error == ""))
    ) | add') || fail 'incomplete app inventory'
  printf '%s\n' "$rows"
  jq -e 'all(.[]; .ok)' <<<"$rows" >/dev/null
}
case "${1-}" in
  list) [[ $# -eq 1 ]] || usage
    exec jq -r 'to_entries[] | [.key, .value.version, .value.format, .value.name] | @tsv' "$manifest" ;;
  json) [[ $# -eq 1 ]] || usage; exec jq . "$manifest" ;;
  check) [[ $# -eq 2 || $# -eq 3 ]] || usage ;;
  check-all) [[ $# -eq 1 ]] || usage; report; exit ;;
  paths|prerequisites|receipt) [[ $# -eq 2 ]] || usage ;;
  verify|fetch|installer|choices) [[ $# -eq 3 ]] || usage ;;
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
  [[ ! -L $app/Contents && -f $plist && ! -L $plist ]] || fail 'missing, nonregular or linked Info.plist'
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
  if jq -e '.signedDisk' <<<"$entry" >/dev/null; then
    /usr/bin/codesign --verify --strict -R="anchor apple generic and certificate leaf[subject.OU] = \"$publisher\"" "$1"
  fi
}
case "$1" in
  paths)
    jq -r --arg home "${HOME:?}" '
      (["primary", "/Applications/" + .name + ".app"]),
      (if .standaloneName then ["alternative", "/Applications/" + .standaloneName + ".app"] else empty end),
      (.secondaryPaths[]? | ["secondary", $home + .[1:]]) | @tsv' <<<"$entry"
    ;;
  prerequisites)
    requirements=$(jq -r '.requires[]?' <<<"$entry")
    if [[ -n $requirements ]]; then
      while IFS= read -r dependency; do
        "$0" check "$dependency"
      done <<<"$requirements"
    fi
    if field registration >/dev/null; then
      support='/Library/Application Support/Maxon'
      [[ -d $support && ! -L $support && -x $support && $(/usr/bin/stat -f %u "$support") == 0 ]] ||
        fail 'verify vendor installation of Maxon App and its shared support directory'
    fi
    echo "$key prerequisites satisfied"
    ;;
  receipt)
    id=$(jq -er '.receipt.id' <<<"$entry") || fail "no package receipt declared for $key"
    optional=$(jq -r '.optionalComponent.id // empty' <<<"$entry")
    extra=null
    if [[ -n $optional ]]; then extra=$(receipt_json "$optional"); fi
    receipt=$(jq -ec --argjson actual "$(receipt_json "$id")" --argjson extra "$extra" '
      {id:.receipt.id, expected:.receipt.version, role:(.receipt.role // "primary"), $actual, ok:(.receipt.version == $actual)}
      + (if .optionalComponent then {optional:{id:.optionalComponent.id,actual:$extra}} else {} end)
    ' <<<"$entry")
    printf '%s\n' "$receipt"
    jq -e '.ok' <<<"$receipt" >/dev/null
    ;;
  choices)
    # An exact inner hash binds the two choice identifiers to their payloads.
    optional=$(jq -er '.optionalComponent.choiceId' <<<"$entry") || fail 'no component choice declared'
    "$0" installer "$key" "$3" >&2
    umask 077
    changes=$(/usr/bin/mktemp)
    trap '/bin/rm -f -- "$changes"' EXIT
    jq -cn --arg id "$optional" '[{choiceIdentifier:$id,choiceAttribute:"selected",attributeSetting:0}]' |
      /usr/bin/plutil -convert xml1 -o - - >"$changes"
    /usr/sbin/installer -showChoicesAfterApplyingChangesXML "$changes" -pkg "$3" -target / |
      /usr/bin/plutil -convert json -o - - |
      jq -e --arg main "$(field choiceId)" --arg extra "$optional" '
        map(select(.choiceAttribute == "selected") | [.choiceIdentifier,.attributeSetting]) |
        sort == ([[$main,1],[$extra,0]] | sort)
      ' >/dev/null || fail 'could not confirm the main application alone'
    /bin/cat "$changes"
    ;;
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
    if [[ $# == 2 ]]; then
      result=0
      rows=$(report "$key") || result=$?
      jq -r '.[] | select(.exists or (.ok | not)) |
         [.key, .path, (.version // "-"), (if .ok then "verified" else .error end)] | @tsv' <<<"$rows"
      exit "$result"
    fi
    path=$3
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
    if [[ $path == "/Applications/$name.app" ]] && registration=$(field registration); then
      "$0" prerequisites "$key"
      registration="/Library/Application Support/Maxon/$registration"
      [[ -f $registration && ! -L $registration && $(/usr/bin/stat -f %u "$registration") == 0 &&
         $(/usr/bin/plutil -extract Path raw -o - "$registration") == "${path%/*}" ]] ||
        fail 'suite registration is missing or refers to a different release'
    fi
    echo "$key $version: version, bundle and nested signatures match"
    ;;
esac
