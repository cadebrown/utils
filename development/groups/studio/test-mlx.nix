# Offline release selection and compatibility checks. No host detection.
let
  select = import ./mlx-wheels.nix;
  check = major: expected: version:
    let
      result = select major;
      inherit (result) wheels lmVersion;
      filename = index: baseNameOf (builtins.elemAt wheels index).url;
      platform = "macosx_${toString expected}_0_arm64.whl";
    in result.minimumMacOS == expected
      && result.mlxVersion == version
      && builtins.length wheels == 3
      && builtins.all (w: builtins.match "sha256-[a-zA-Z0-9+/]{43}=" w.hash != null) wheels
      && filename 0 == "mlx-${version}-cp314-cp314-${platform}"
      && filename 1 == "mlx_metal-${version}-py3-none-${platform}"
      && filename 2 == "mlx_lm-${lmVersion}-py3-none-any.whl";
in
assert !(builtins.tryEval (select 13)).success;
assert !(builtins.tryEval (select "27")).success;
assert check 14 14 "0.32.4";
assert check 15 15 "0.33.0";
assert check 25 15 "0.33.0";
assert check 26 26 "0.33.0";
assert check 27 27 "0.33.0";
assert check 28 27 "0.33.0";
true
