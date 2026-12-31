# Choose a complete, matching Apple silicon pair without querying the build host.
major:
assert builtins.isInt major && major >= 14 || throw "MLX Metal requires a macOS major version of at least 14";
let
  minimumMacOS = if major >= 27 then 27 else if major >= 26 then 26 else if major >= 15 then 15 else 14;
  mlxVersion = if minimumMacOS == 14 then "0.32.4" else "0.33.0";
  lmVersion = "0.32.2";
  base = "https://files.pythonhosted.org/packages";
  platform = "macosx_${toString minimumMacOS}_0_arm64.whl";
  pair = {
    "14" = {
      python = "99/2f/ed874a2de4ad30b47f27960373880aa24b53d8963ea81125e12e460340c2";
      pythonHash = "sha256-8ebvRB4eLOVBWQIqj6VZf46k96zyeHUgScT3dLvQUB0=";
      metal = "77/24/7e5b7ed5d28abacab4577c7a8dd1fca6e9058504f5f95ae4333c09420e2e";
      metalHash = "sha256-gBmy22IlmSZ9ZswWiy8Nv1r5KXkKbDs5E+AOq8QqeUc=";
    };
    "15" = {
      python = "09/bc/d3c2dfbbc0aecd65d5b2229006794fe2f6d0b0c501729483cccc1ba1b951";
      pythonHash = "sha256-DFdQ4R0iASbuEv65HVkjJsOzdnWWbfmwBtp+TtnQOPQ=";
      metal = "40/38/cf323af2368b4475c7d61fec941e39c7d70f5c0f1d2908abbb3ee32209a7";
      metalHash = "sha256-+iP+2R8xSrVYKq/Drvcx0WtPCsMRMiNj+mBIF826oZM=";
    };
    "26" = {
      python = "19/83/cd7762646befd961e43a5805128c8c8dd7e1420ed4cdbf998d01404eb5d4";
      pythonHash = "sha256-ihX5jbSL8ZCwWJQW3fz3j8Sv/YHJmTCRf9buRnq4VXo=";
      metal = "ca/61/cf1053951a27d0026b634f4ad46b860ff082404c44836e24a6af7ea80d0e";
      metalHash = "sha256-qdf9uFhumSgKsl49m5eKAJUfgUfo8j4s7FTIW70pn7c=";
    };
    "27" = {
      python = "46/40/11db463ba17db0a580e2203507fabd5e31ec7d8a84fd90ada80198c698c7";
      pythonHash = "sha256-WW6cp9W0TykWRg5ficsSLhOu9WoKJKYC3sTnPNJLGYA=";
      metal = "e6/a0/07d860dc4c2a7502c8620a454975095e5423c3fa5686d9cbf69cb9698a11";
      metalHash = "sha256-ut097NW72d3ZBabzXlrGERpypDKUrNBnm1QUq52vxuA=";
    };
  }.${toString minimumMacOS};
in {
  inherit minimumMacOS mlxVersion lmVersion;
  wheels = [
    {
      url = "${base}/${pair.python}/mlx-${mlxVersion}-cp314-cp314-${platform}";
      hash = pair.pythonHash;
    }
    {
      url = "${base}/${pair.metal}/mlx_metal-${mlxVersion}-py3-none-${platform}";
      hash = pair.metalHash;
    }
    {
      url = "${base}/d1/4f/000eefdeb41388782b47e7f39904cf2d9e7e49a60df5e172097c358dba8e/mlx_lm-${lmVersion}-py3-none-any.whl";
      hash = "sha256-XAmRJIz/9YclA9dPRm0lMt2Mt/s2cMub56BtcwXa3AQ=";
    }
  ];
}
