# No network, nixpkgs or populated store required.
let
  inherit (builtins) all attrNames deepSeq elem hasAttr length match tryEval;
  select = enable: import ./. {
    inherit enable;
    pkgs.fetchzip = { name, url, hash }:
      assert name == "source";
      assert match "sha256-[A-Za-z0-9+/]{43}=" hash != null;
      url;
  };
  inherit (select [ ]) catalog;
  names = attrNames catalog;
  valid = name:
    let
      pin = catalog.${name};
      root = "${pin.origin}/archive/${pin.revision}.tar.gz";
      expected = if pin.directory == "." then root else "${root}/${pin.directory}";
    in
    match "[a-z0-9]+(-[a-z0-9]+)*" name != null
    && !(hasAttr name (builtins.readDir ../skills))
    && match "https://github[.]com/[A-Za-z0-9_-]+/[A-Za-z0-9_.-]+" pin.origin != null
    && match "[0-9a-f]{40}" pin.revision != null
    && (pin.directory == "." ||
        match "([.](agents|claude)/)?[a-z0-9-]+(/[a-z0-9-]+)*" pin.directory != null)
    && elem pin.license [
      "Apache-2.0" "MIT" "Apache-2.0 OR MIT"
      "Apache-2.0 WITH LLVM-exception" "CC-BY-4.0 AND Apache-2.0"
    ]
    && (!(pin ? rawLicenseHash) || (pin.licenseFiles == [ "LICENSE" ] &&
        match "sha256-[A-Za-z0-9+/]{43}=" pin.rawLicenseHash != null))
    && all (other: other != name && catalog.${other}.origin == pin.origin &&
        catalog.${other}.revision == pin.revision) (pin.requires or [])
    && pin.licenseFiles != [ ] && pin.description != ""
    && (select names).sources.${name} == expected;
  rejected = enable: !(tryEval (deepSeq (select enable) true)).success;
in
assert (import ./. { pkgs = { }; }).sources == { };
assert all valid names;
assert attrNames (select [ "uv" "llvm" "uv" ]).sources == [ "llvm" "uv" ];
assert (select [ "uv" ]).sources.uv ==
  "${catalog.uv.origin}/archive/${catalog.uv.revision}.tar.gz/plugins/astral/skills/uv";
assert rejected [ "uv" "../missing" ];
assert rejected [ "mojo-gpu-fundamentals" ];
assert attrNames (select [ "mojo-syntax" "mojo-gpu-fundamentals" ]).sources ==
  [ "mojo-gpu-fundamentals" "mojo-syntax" ];
assert rejected [ false ];
assert rejected "uv";
{ checked = length names; }
