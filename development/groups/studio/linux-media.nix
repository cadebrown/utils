# Keep channel packages once they catch up. Earlier releases use the same
# Nixpkgs build flags, launchers and codecs with a newer upstream source.
{ pkgs }:
let
  inherit (pkgs) lib;
  # OBS needs uncompiled sources. Use the MIT-licensed Steinberg 3.8 SDK,
  # with the same tag and documentation exclusion as Nixpkgs' six-sines.
  vst3 = pkgs.fetchFromGitHub {
    owner = "steinbergmedia";
    repo = "vst3sdk";
    rev = "v3.8.0_build_66";
    fetchSubmodules = true;
    hash = "sha256-9HnDOOiKT0ploNJukk4vcZjBLS5gL4SdvmfFqZJPIxA=";
    postFetch = ''rm -rf "$out/doc"'';
  };
in
assert pkgs.stdenv.hostPlatform.system == "x86_64-linux";
{
  obs-studio = if lib.versionAtLeast pkgs.obs-studio.version "33.1.0"
    then pkgs.obs-studio
    else pkgs.obs-studio.overrideAttrs (final: previous: {
      version = "33.1.0";
      cmakeFlags = previous.cmakeFlags ++ [ (lib.cmakeFeature "STEINBERG_VST3_PATH" "${vst3}") ];
      src = pkgs.fetchFromGitHub {
        owner = "obsproject";
        repo = "obs-studio";
        tag = final.version;
        fetchSubmodules = true;
        hash = "sha256-PH2Ou6BxTLklTePtavYoCXWdqDNNVYY1FlgR37yIaiM=";
      };
    });

  audacity = if lib.versionAtLeast pkgs.audacity.version "4.0.2"
    then pkgs.audacity
    else pkgs.audacity.overrideAttrs (final: previous: {
      version = "4.0.2";
      # 4.0.2 resolves additional dependencies under the channel's SYSTEM
      # policy, including the LV2 discovery and hosting libraries.
      buildInputs = previous.buildInputs ++ (with pkgs; [
        libid3tag sqlite twolame soxr soundtouch
        # SBSMSBase uses Slide::getInverseStretchedTime, absent in 2.0.2.
        libsbsms_2_3_0
        lilv suil zix lv2 rapidjson
      ]);
      cmakeFlags = previous.cmakeFlags ++ [ (lib.cmakeFeature "VST3SDK" "${vst3}") ];
      # CMake find_library adds the Unix lib prefix itself.
      postPatch = previous.postPatch + ''
        substituteInPlace muse_deps/recipes/libid3tag/meta.cmake \
          --replace-fail 'set(DEP_LIBS libid3tag)' 'set(DEP_LIBS id3tag)'
      '';
      src = pkgs.fetchurl {
        url = "https://github.com/audacity/audacity/releases/download/Audacity-${final.version}/audacity-sources-${final.version}.tar.xz";
        hash = "sha256-R5nCzi3qus8r6NbWs8WlYhvNOqz3wcOL0KPyWY8QNMA=";
      };
      # Upstream changed the deployment target. Preserve the other two
      # framework patches as well as the Linux/Qt postPatch fixes.
      patches = builtins.filter
        (patch: baseNameOf (toString patch) != "audacity-deployment-target.patch")
        previous.patches;
    });
}
