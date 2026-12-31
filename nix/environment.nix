# Keep evaluation cheap. Actual executable names only exist after the build.
{ pkgs, groups, roots ? [], fullDocs ? true }:
let
  inherit (pkgs) lib;
  # Keep a reference to the existing flake source. Interpolating a path
  # directly would import a second copy under a hash-prefixed name.
  recipes = builtins.path { path = pkgs.path; name = "source"; };
  sorted = xs: lib.sort builtins.lessThan (lib.unique xs);
  slug = name: if name == "localML" then "local-ml" else lib.concatMapStrings (c:
    if lib.toLower c == c then c else "-${lib.toLower c}"
  ) (lib.stringToCharacters name);
  packages = lib.unique (lib.concatMap (g: g.packages) (builtins.attrValues groups));
  byName = lib.groupBy lib.getName packages;
  # An explicit development or terminfo output belongs to its own group.
  # Use a store fingerprint only when even the version and output coincide.
  qualify = package:
    let
      name = lib.getName package;
      output = package.outputName or "out";
      version = lib.getVersion package;
      variants = byName.${name};
      manyVersions = lib.any (p: lib.getVersion p != version) variants;
      useSuffix = output != "out" && builtins.length variants > 1;
    in name
      + lib.optionalString manyVersions ("-" + lib.strings.sanitizeDerivationName version)
      + lib.optionalString useSuffix (".${output}");
  byLabel = lib.groupBy qualify packages;
  packageKey = package:
    let label = qualify package;
    in label + lib.optionalString (builtins.length byLabel.${label} > 1)
      ("-" + builtins.substring 0 10 (builtins.hashString "sha256" (builtins.unsafeDiscardStringContext (toString package))));
  # Make fixed sources and release archives individually retrievable. Never
  # infer a local input from an arbitrary pathname in package metadata.
  input = package:
    let source = (package.workstationReference or package).src or null;
    in if lib.isDerivation source && (source.outputHash or "") != ""
      && builtins.isString source.outputHash then source else null;
  # Classify the retrievable artifact using evaluation metadata. Never put
  # its outPath or fetch URL into the library's build inputs.
  inputKind = src:
    if src == null then null
    else if src ? repo && src ? rev && (src.outputHashMode or "") == "recursive"
      then "repository"
    else if (src.outputHashMode or "") != "flat" then "unknown"
    else if builtins.match ".*[.](tar([.](gz|xz|bz2|zst))?|tgz|zip|7z)" (src.name or "")
      != null then "archive"
    else "file";
  # These small manuals are separate derivations in the selected LLVM set,
  # rather than outputs of the compiler packages. Avoid attaching them to
  # cross-version tools, extra outputs or unrelated packages with similar names.
  nativeManuals = package:
    let
      llvm = pkgs.llvmPackages;
      owner = {
        clang-wrapper = "clang";
        llvm = "llvm";
        lldb = "lldb";
      }.${lib.getName package} or null;
      manual = llvm."${owner}-manpages" or null;
    in lib.optional (owner != null && package.outPath == llvm.${owner}.outPath
      && manual != null && lib.getVersion manual == lib.getVersion package
      && lib.meta.availableOn pkgs.stdenv.hostPlatform manual) manual;
  packageInputs = lib.filterAttrs (_: value: value != null) (builtins.listToAttrs
    (map (package: lib.nameValuePair (packageKey package) (input package)) packages));
  metadata = lib.mapAttrs (name: group: {
    inherit (group) description workflow;
    skill = "profile-${slug name}";
    packages = sorted (map packageKey group.packages);
    external = group.external or [];
  }) groups;
  record = package:
    let
      reference = package.workstationReference or package;
      homepage = reference.meta.homepage or null;
      url = if builtins.isList homepage then lib.head (homepage ++ [null]) else homepage;
      # Only reference recipes from the pinned package tree, never arbitrary paths.
      src = toString pkgs.path;
      position = reference.meta.position or "";
      file = lib.head (lib.splitString ":" (if builtins.isString position then position else ""));
      recipe = if lib.hasPrefix (src + "/") file && lib.hasSuffix ".nix" file && !(lib.hasInfix "/../" file)
        then "${recipes}/${lib.removePrefix (src + "/") file}" else null;
      extra = lib.filter (n: builtins.elem n (reference.outputs or []))
        [ "doc" "man" "info" "devdoc" "devman" "devinfo" "html" ];
    in {
      name = packageKey package;
      inputKind = inputKind (input package);
      hasBinary = lib.any (type: !(type.isSource or true))
        (lib.toList (reference.meta.sourceProvenance or []));
      version = toString (lib.getVersion package);
      description = package.meta.description or (reference.meta.description or null);
      homepage = if builtins.isString url && lib.hasPrefix "https://" url then url else null;
      inherit recipe;
      bins = lib.unique [ (toString package) (toString (lib.getBin package)) ];
      docs = lib.unique ([ (toString package) (toString reference) ] ++ lib.optionals fullDocs
        (map (output: toString reference.${output}) extra
          ++ map toString (nativeManuals reference ++ (package.workstationDocs or []))));
    };
  library = pkgs.runCommandLocal "workstation-environment" {
    nativeBuildInputs = [ pkgs.python3 ];
    passAsFile = [ "manifest" ];
    manifest = builtins.toJSON { groups = metadata; packages = map record packages; };
  } ''
    python3 -I ${./environment.py} "$manifestPath" "$out"
  '';
  guides = builtins.attrValues metadata;
in {
  inherit library packageKey packageInputs;
  descriptions = builtins.listToAttrs (map (g: lib.nameValuePair g.skill g.description) guides);
  sources = builtins.listToAttrs (lib.concatMap (root: map (g:
    lib.nameValuePair "${root}/skills/${g.skill}" "${library}/groups/${g.skill}"
  ) guides) roots);
}
