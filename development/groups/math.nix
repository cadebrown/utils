{ pkgs, ... }:
let
  inherit (pkgs) lib;
  host = pkgs.stdenv.hostPlatform;
in
{
  description = "Calculate with PARI/GP and FLINT, and solve constraints with SMT, SAT and MiniZinc.";
  workflow = "Use `gp` to check small cases and link FLINT for exact arithmetic in C. Run `minizinc --solver gecode model.mzn` for finite-domain models or `z3 model.smt2` for SMT. For DIMACS input, compare `cadical instance.cnf` and `kissat instance.cnf` and verify the reported result against the original problem.";
  # Both ship gecode.msc. Prefer MiniZinc's absolute solver and library paths
  # while keeping Gecode's three standalone commands on PATH.
  packages = with pkgs; [ pari flint z3 minizinc (lib.lowPrio gecode) cadical kissat ];
  external = [
    (if host.system == "x86_64-linux" then
      "Wolfram Engine requires a license, the matching vendor installer for pkgs.wolfram-engine, explicit unfree approval and separate activation"
    else
      "Wolfram Engine requires a supported vendor installation, license and separate activation")
  ];
}
