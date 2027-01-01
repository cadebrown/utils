# Own plain files and session variables through Home Manager. Export only the
# names of settings to discovery. Values stay in their normal Nix outputs.
{ lib, system, versions, packageGroups, generatedFiles, nativePreferences ? {},
  sessionVariables ? {}, settings ? {}, excludedFiles ? [], reservedFiles ? [],
  integrations ? {} }:
let
  inherit (builtins) all any attrNames filter hasAttr isAttrs isList isString
    mapAttrs match;
  sorted = xs: lib.sort builtins.lessThan (lib.unique xs);
  simple = s: isString s && match ".*[^[:space:]].*" s != null
    && match ".*[[:cntrl:]].*" s == null;
  relative = path: simple path && !lib.hasInfix "\\" path
    && all (s: !(builtins.elem s [ "" "." ".." ])) (lib.splitString "/" path);
  validEnv = key: match "[A-Za-z_][A-Za-z0-9_]*" key != null;
  valid = name: entry:
    assert hasAttr name versions || throw "Settings refer to an unselected package: ${name}";
    assert isAttrs entry && removeAttrs entry [ "files" "environment" "manual" "ownership" ] == {}
      || throw "Unknown package settings field for ${name}";
    assert !(entry ? ownership) || simple entry.ownership
      || throw "Expected an ownership policy name for ${name}";
    assert isAttrs (entry.files or {}) && lib.all (path:
      relative path && isString entry.files.${path}) (attrNames (entry.files or {}))
      || throw "Expected home-relative text files for ${name}";
    assert isAttrs (entry.environment or {}) && all (k:
      validEnv k && isString entry.environment.${k}) (attrNames (entry.environment or {}))
      || throw "Expected named session variables for ${name}";
    assert isList (entry.manual or []) && all simple (entry.manual or [])
      || throw "Expected short nonsecret manual steps for ${name}";
    true;
  checked = all (n: valid n settings.${n}) (attrNames settings);
  merge = field: initial: lib.foldl' (acc: name: let
    additions = settings.${name}.${field} or {};
    conflict = attrNames (builtins.intersectAttrs additions acc);
  in if conflict == [] then acc // additions else
    throw "Duplicate ${field} declaration for ${name}") initial (attrNames settings);
  extra = merge "files" {};
  # A second spelling must not evade the ownership check on a typical Mac.
  normalize = if lib.hasSuffix "-darwin" system then lib.toLower else lib.id;
  overlap = a: b: let first = normalize a; second = normalize b; in
    first == second || lib.hasPrefix (first + "/") second || lib.hasPrefix (second + "/") first;
  # Never replace editable target files with immutable links. These paths
  # belong to the existing settings and agent mergers, even on a fresh home.
  writable = [
    ".codex/config.toml" ".codex/hooks.json" ".claude/settings.json"
    ".config/devin/config.json" ".pi/agent/settings.json" ".gemini/settings.json"
    ".kimi-code/config.toml" ".kimi-code/tui.toml" ".copilot/settings.json"
    ".cursor/cli-config.json" ".gemini/antigravity-cli/settings.json"
    ".grok/config.toml" ".config/opencode/opencode.json"
    ".claude.json" ".cursor/mcp.json" ".copilot/mcp-config.json"
    ".gemini/config/mcp_config.json" ".kimi-code/mcp.json" ".pi/agent/mcp.json"
    ".config/devin/mcp_config.json" ".config/Code/User/mcp.json"
    "Library/Application Support/Code/User/mcp.json"
    ".config/vscode/settings.json" ".config/cursor/settings.json"
    ".config/linearmouse/linearmouse.json" ".config/zed/settings.json"
    ".config/helix/config.toml" ".config/helix/languages.toml"
    "Library/Application Support/Claude/claude_desktop_config.json"
    "Library/Application Support/obs-studio/global.ini"
    ".config/omniwm" ".config/hammerspoon" ".hammerspoon"
  ] ++ lib.concatMap (app: [
    ".config/${app}/User/settings.json" "Library/Application Support/${app}/User/settings.json"
  ]) [ "Code" "Cursor" "Antigravity IDE" ];
  protected = attrNames generatedFiles ++ reservedFiles ++ writable ++ [
    ".config/setup" ".config/agents" ".ssh" ".gnupg" ".git"
    ".profile" ".zprofile" ".bash_profile"
  ];
  paths = attrNames extra;
  checkedPaths = all (path:
    !any (overlap path) protected
    && !any (other: other != path && overlap other path) paths
  ) paths;
  allVariables = merge "environment" sessionVariables;
  files = builtins.removeAttrs (generatedFiles // extra) excludedFiles;
  known = import ./settings-bindings.nix;
  present = attrs: filter (n: hasAttr n attrs);
  # Attribute only declared routes, without promoting client registrations to
  # package settings. Don't export compiler paths or command arguments.
  serverFile = ".config/agents/lsp/servers.json";
  servers = builtins.fromJSON (builtins.unsafeDiscardStringContext (files.${serverFile} or "{}"));
  owner = command: {
    clangd = "clang-tools"; rust-analyzer = "rustup"; lake = "elan"; tsc = "typescript";
    mlir-lsp-server = "mlir"; mlir-pdll-lsp-server = "mlir"; tblgen-lsp-server = "mlir";
    docker-langserver = "dockerfile-language-server"; harper-ls = "harper";
    vscode-html-language-server = "vscode-langservers-extracted";
    vscode-css-language-server = "vscode-langservers-extracted";
    vscode-json-language-server = "vscode-langservers-extracted";
    sourcekit-lsp = "swift-tools";
  }.${command} or command;
  routes = lib.groupBy (key: owner (builtins.baseNameOf servers.${key}.command)) (attrNames servers);
  # Compiler caching and the linker are conditional. A CMake template alone
  # cannot establish that it uses either program.
  cmakeBindings = name:
    let uses = path: marker: lib.optional (lib.hasInfix marker (files.${path} or "")) path;
        llvm = ".config/setup/toolchains/llvm.cmake";
    in if name == "ccache" then
      uses llvm "/bin/ccache" ++ uses ".config/setup/toolchains/apple.cmake" "/bin/ccache"
    else if name == "lld" then uses llvm "/bin/ld64.lld"
    else if name == "llvm.dev" then uses llvm "set(LLVM_DIR "
    else [];
  row = name: version:
    let
      cfg = settings.${name} or {};
      record = known.${name} or {};
    in {
      inherit version;
      groups = sorted (filter (g: builtins.elem name packageGroups.${g}) (attrNames packageGroups));
      files = sorted (present files ((record.files or []) ++ attrNames (cfg.files or {}))
        ++ cmakeBindings name);
      templates = sorted (present files (record.templates or []));
      environment = sorted (present allVariables ((record.environment or []) ++ attrNames (cfg.environment or {})));
      native = if builtins.elem ".config/setup/templates/macos-defaults.json" excludedFiles
        then [] else sorted (present nativePreferences (record.native or []));
      integrations = sorted ((integrations.${name} or [])
        ++ map (key: "Language server route ${key}") (routes.${name} or []));
      manual = sorted ((record.manual or []) ++ (cfg.manual or []));
    };
  manifest = { schemaVersion = 1; inherit system; packages = mapAttrs row versions; };
  ownership = import ./package-settings-ownership.nix {
    inherit manifest;
    overrides = mapAttrs (_: entry: entry.ownership) (lib.filterAttrs (_: entry: entry ? ownership) settings);
  };
in
assert checked;
assert checkedPaths || throw "A package file overlaps another owner or a reserved location";
assert builtins.seq allVariables true;
{
  inherit manifest ownership;
  files = extra // { ".config/setup/package-ownership.json" = builtins.toJSON ownership + "\n"; };
  environment = allVariables;
}
