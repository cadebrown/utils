# Exercise the actual stdio protocol without any real project or editor.
{ pkgs }:
let
  server = import ./. { inherit pkgs; };
in
pkgs.runCommand "check-julia-language-server" {} ''
  ${pkgs.python3}/bin/python -IB ${./smoke.py} ${server}/bin/julia-language-server
  touch "$out"
''
