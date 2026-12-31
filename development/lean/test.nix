# Build in a disposable home. All tools are local, including both project pins.
{ pkgs }:
let
  selected = import ../. { inherit pkgs; enable = [ "lean" ]; };
  workstation = pkgs.lib.findFirst (p: pkgs.lib.getName p == "lean-workstation")
    (throw "Lean group missing lean-workstation") selected.packages;
  profile = pkgs.buildEnv {
    name = "lean-test-profile";
    paths = selected.packages;
    pathsToLink = [ "/bin" "/share" ];
  };
in
pkgs.runCommand "lean-workstation-check" {} ''
  set -eu
  export LEAN_NUM_THREADS=1
  unset ELAN_HOME ELAN_TOOLCHAIN LEAN_SYSROOT LEAN_PATH
  fresh() {
    export HOME="$TMPDIR/$1"
    mkdir -p "$HOME"
    cd "$HOME"
    ln -s ${profile} .nix-profile
    export PATH="$HOME/.nix-profile/bin:${pkgs.lib.makeBinPath [ pkgs.coreutils pkgs.diffutils pkgs.gnugrep ]}"
  }
  slot=.elan/toolchains/workstation
  settings=.elan/settings.toml
  target=.nix-profile/share/lean-workstation/toolchain

  fresh "clean home"
  if lean-workstation status; then exit 1; fi
  test ! -e .elan
  test "$(command -v lean)" -ef ${pkgs.elan}/bin/lean
  test "$(command -v lake)" -ef ${pkgs.elan}/bin/lake
  lean-workstation enroll
  lean-workstation status
  test "$(readlink "$slot")" = "$HOME/$target"
  cp "$settings" first.toml
  lean-workstation enroll
  cmp first.toml "$settings"
  lean --version | grep -F '${workstation.version}'
  lake --version | grep -F '${workstation.version}'
  echo 'import Std' > Demo.lean
  echo 'example (n : Nat) : n + 0 = n := rfl' >> Demo.lean
  lean -j1 -o Demo.olean Demo.lean
  test -s Demo.olean

  # Select a second local name to exercise Elan's real directory lookup.
  elan toolchain link project "$HOME/$target"
  mkdir -p project/src
  echo project > project/lean-toolchain
  printf 'name = "sample"\n' > project/lakefile.toml
  (
    cd project/src
    elan which lean | grep -F '/toolchains/project/bin/lean'
    lean-workstation enroll
    elan which lean | grep -F '/toolchains/project/bin/lean'
    echo '#check Nat.succ' | lean-pad | grep -F Nat.succ
  )
  test "$(cat project/lean-toolchain)" = project
  export LEAN_PAD_DIR="$HOME/project"
  echo '#check Nat.succ' | lean-pad --scratch | grep -F Nat.succ
  unset LEAN_PAD_DIR
  cmp first.toml "$settings"

  # Simulate moving a profile symlink, then roll back without relinking Elan.
  mkdir -p next/share/lean-workstation/toolchain/bin
  printf '#!%s\necho fixture\n' '${pkgs.runtimeShell}' > next/share/lean-workstation/toolchain/bin/lean
  chmod +x next/share/lean-workstation/toolchain/bin/lean
  ln -sfn "$HOME/next" .nix-profile
  test "$(${pkgs.elan}/bin/lean --version)" = fixture
  ln -sfn ${profile} .nix-profile
  lean-workstation status
  lean --version | grep -F '${workstation.version}'
  cmp first.toml "$settings"

  fresh pristine
  mkdir -p .elan/toolchains
  elan dump-state --no-net >/dev/null
  lean-workstation enroll
  lean-workstation status

  # A system-integrated home can expose bin/ through /etc/profiles even
  # when it filters private share/ directories from that system path.
  fresh integrated
  export XDG_STATE_HOME="$HOME/test state"
  hm="$XDG_STATE_HOME/home-manager/gcroots"
  mkdir -p "$hm" generation
  ln -s ${profile} generation/home-path
  ln -s "$HOME/generation" "$hm/current-home"
  export PATH="${profile}/bin:$PATH"
  unlink .nix-profile
  lean-workstation enroll
  lean-workstation status
  test "$(readlink "$slot")" = "$hm/current-home/home-path/share/lean-workstation/toolchain"
  lean --version | grep -F '${workstation.version}'
  unset XDG_STATE_HOME

  fresh existing
  elan toolchain link existing "$HOME/$target"
  elan default existing
  cp "$settings" first.toml
  if lean-workstation enroll; then exit 1; fi
  test ! -L "$slot"
  lean-workstation link
  lean-workstation link
  cmp first.toml "$settings"
  elan which lean | grep -F '/toolchains/existing/bin/lean'
  lean +workstation --version | grep -F '${workstation.version}'

  fresh custom
  mkdir -p .elan/toolchains
  elan dump-state --no-net >/dev/null
  echo '# Preserve this comment' >> "$settings"
  cp "$settings" first.toml
  if lean-workstation enroll; then exit 1; fi
  cmp first.toml "$settings"
  test ! -L "$slot"
  ln -s "$HOME/unrelated" "$slot"
  if lean-workstation link; then exit 1; fi
  test "$(readlink "$slot")" = "$HOME/unrelated"
  cmp first.toml "$settings"
  touch "$out"
''
