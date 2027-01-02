# Optional full ownership of the ordinary Gradle user properties file.
# Select only when the file is exclusively for these nonsecret defaults.
{ caching ? true, daemon ? true, parallel ? true }:
assert builtins.all builtins.isBool [ caching daemon parallel ];
let
  enabled = flag: if flag then "true" else "false";
in {
  files.".gradle/gradle.properties" = ''
    org.gradle.caching=${enabled caching}
    org.gradle.daemon=${enabled daemon}
    org.gradle.parallel=${enabled parallel}
  '';
}
