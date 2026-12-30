{ pkgs, ... }:
let
  # The upstream arm64 tools avoid a Bazel/Clang module-map failure on macOS.
  verible = if pkgs.stdenv.hostPlatform.system == "aarch64-darwin"
    then import ./verible-darwin.nix { inherit pkgs; }
    else pkgs.verible;
in
{
  description = "Hardware design, simulation, formal verification, waveforms and embedded development.";
  workflow = "Lint and simulate designs with Verilator or Icarus and use Verible and Slang for SystemVerilog analysis. Use Yosys and SymbiYosys with an appropriate solver for synthesis and formal checks. Inspect waveforms with Surfer and manage reusable cores with FuseSoC. For embedded projects, inspect platformio.ini and use pio run to build. Review board and serial port selection before uploading firmware.";
  packages = with pkgs; [ verilator iverilog verible sv-lang yosys sby yices bitwuzla surfer fusesoc platformio ];
  external = [];
}
