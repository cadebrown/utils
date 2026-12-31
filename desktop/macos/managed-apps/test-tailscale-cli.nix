{ pkgs }:
let
  sample = pkgs.writeShellScript "fake-tail-client" ''
    [[ "$TAILSCALE_BE_CLI" == 1 ]] || exit 3
    [[ "$#" == 3 && "$1" == "status" && "$2" == "--json" && "$3" == "two words" ]] || exit 4
    printf 'test output\n'
    exit 21
  '';
  launcher = executable: import ./tailscale-cli.nix { inherit pkgs executable; };
in
pkgs.runCommand "check-system-tailscale-cli" {} ''
  export TAILSCALE_BE_CLI=0
  code=0
  ${launcher (toString sample)} status --json "two words" >result || code=$?
  test "$code" = 21
  grep -Fxq "test output" result
  test "$TAILSCALE_BE_CLI" = 0
  code=0
  ${launcher "${pkgs.emptyDirectory}/Missing app"} version >result 2>message || code=$?
  test "$code" = 127 && test ! -s result
  grep -q 'unavailable' message
  touch "$out"
''
