#!/usr/bin/env bash
# Invoked by the Home Manager activation hook with pinned tools.
set -eu
target=$1 source=$2 ps_bin=$3 rsync_bin=$4
shift 4

for name in "$@"; do
  if [[ ! -d "$source/$name" ]]; then
    printf >&2 'Selected login application %s is absent from home.packages; activation stopped.\n' "$name"
    exit 1
  fi
done

if [[ -L "$target" ]]; then
  printf >&2 'Cannot safely update a symlinked application directory %s. Resolve the linkApps migration before switching.\n' "$target"
  exit 1
fi
[[ -e "$target" ]] || exit 0
if [[ ! -d "$target" || ! -r "$target" || ! -x "$target" ]]; then
  printf >&2 'Cannot inspect the copied application directory; activation stopped.\n'
  exit 1
fi

# Darwin comm prints executable paths without arguments. Require at least
# one absolute path so a failed or unusable snapshot cannot look idle.
if ! paths=$("$ps_bin" -axww -o comm= 2>/dev/null) || [[ $'\n'$paths != *$'\n/'* ]]; then
  printf >&2 'Cannot inspect running applications; activation stopped.\n'
  exit 1
fi

# Match the first app containing the executable. Keep its subfolders so
# equally named bundles in two suites are compared to the right candidates.
seen=$'\n'
while IFS= read -r executable; do
  [[ $executable == "$target/"*.app/Contents/* ]] || continue
  relative=${executable#"$target/"}
  relative=${relative%%.app/Contents/*}.app
  [[ $seen != *$'\n'"$relative"$'\n'* ]] || continue
  seen+="$relative"$'\n'

  # Never follow an ambiguous path from a process listing outside the copy.
  bundle=$target
  IFS=/ read -ra parts <<< "$relative"
  for part in "${parts[@]}"; do
    bundle="$bundle/$part"
    if [[ -z $part || $part == . || $part == .. || -L $bundle ]]; then
      printf >&2 'Cannot inspect running application path; activation stopped.\n'
      exit 1
    fi
    # A stale process path can outlive a bundle moved out of this tree.
    [[ -e $bundle ]] || continue 2
    if [[ ! -d $bundle || ! -r $bundle || ! -x $bundle ]]; then
      printf >&2 'Cannot inspect running application directory; activation stopped.\n'
      exit 1
    fi
  done
  candidate="$source/$relative"
  if [[ ! -d "$candidate" ]]; then
    printf >&2 'Cannot update running application %s: it would be removed. Quit it and retry.\n' "$bundle"
    exit 1
  fi
  if ! changes=$("$rsync_bin" --recursive --checksum --perms --links --copy-unsafe-links \
    --specials --delete --chmod=+w --dry-run --itemize-changes "$candidate/" "$bundle/" 2>/dev/null); then
    printf >&2 'Cannot compare running application %s; activation stopped.\n' "$bundle"
    exit 1
  fi
  if [[ -n "$changes" ]]; then
    printf >&2 'Cannot update running application %s. Quit it and retry.\n' "$bundle"
    exit 1
  fi
done <<< "$paths"
