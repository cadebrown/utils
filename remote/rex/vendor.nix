# Immutable official release flake; the hash covers its unpacked contents.
builtins.fetchTarball {
  url = "https://pkgs.superlogical.com/rex/nix/stable/1.0.1.tar.gz";
  sha256 = "sha256-XsMHbwTwIsvGv53ffvOh1uXjt6u3FiDJWQxrCCQEXO0=";
}
