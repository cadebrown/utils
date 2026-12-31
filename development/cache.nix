# Render one local cache for both terminal and graphical builds. An absolute
# home is an input because sccache does not expand $HOME in its TOML.
{ homeDirectory, limitGiB ? 10 }:
let
  relative = ".config/sccache/config";
in
assert builtins.isString homeDirectory
  && builtins.match "/[^/[:cntrl:]]+(/[^/[:cntrl:]]+)*" homeDirectory != null
  && builtins.match ".*/[.][.]?(/.*)?" homeDirectory == null
  || throw "Provide a normalized absolute home directory for the local build cache";
assert builtins.isInt limitGiB && limitGiB >= 1 && limitGiB <= 1048576;
{
  environment.SCCACHE_CONF = "${homeDirectory}/${relative}";
  files.${relative} = ''
    client_side_mode = false

    [cache.disk]
    dir = ${builtins.toJSON (homeDirectory + "/.cache/sccache")}
    size = ${toString (limitGiB * 1024 * 1024 * 1024)}

    [cache.disk.preprocessor_cache_mode]
    use_preprocessor_cache_mode = true
    file_stat_matches = false
    use_ctime_for_stat = true
    ignore_time_macros = false
    skip_system_headers = false
    hash_working_directory = true
  '';
}
