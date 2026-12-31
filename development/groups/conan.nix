{ pkgs }:
let
  inherit (pkgs) conan lib python3Packages;
  # This release uses the standard library to parse ISO dates on Python
  # 3.11+, so we can use the locked Python environment without a downgrade.
  version = "2.36.0";
  current = if lib.versionAtLeast conan.version version then conan else
    conan.overridePythonAttrs (old: {
      inherit version;
      src = pkgs.fetchFromGitHub {
        owner = "conan-io";
        repo = "conan";
        tag = version;
        hash = "sha256-mPtsq4kemEbno7+rk426Jm5uhS1HICB9Q6uGWbc8swg=";
      };
      dependencies = lib.unique (old.dependencies ++ [ python3Packages.truststore ]);
    });
in
if current.version != version then current else
current.overridePythonAttrs (old: {
  # Concurrent cache saves overwrite / remove one another's pkglist.json,
  # including when the unmodified compression tests run under pytest-xdist.
  # Give each save its own directory and clean it up even on a failed save.
  patches = (old.patches or []) ++ [ ./conan-cache-temp.patch ];
} // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
  # The install-name test requests any CMake. Use the Nix build input via
  # Conan's test configuration instead of its hosted runner's CMake path.
  preCheck = (old.preCheck or "") + ''
    echo 'tools_locations = {"cmake": {"default": "system", "system": {}}}' > test/conftest_user.py
  '';
})
