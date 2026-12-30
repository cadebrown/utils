prev:
if prev.stdenv.hostPlatform.system == "aarch64-darwin" && prev.sv-lang.version == "12.2" then
  prev.sv-lang.overrideAttrs (old: {
    # libc++ std::any requires the same type identity across Slang and its
    # consumers, including consumers built with hidden visibility.
    postConfigure = (old.postConfigure or "") + ''
      substituteInPlace source/slang/slang_export.h \
        --replace-fail '#  define SLANG_EXPORT' '#  define SLANG_EXPORT __attribute__((visibility("default")))'
    '';
    version = "12.3";
    src = prev.fetchFromGitHub {
      owner = "MikePopoloski";
      repo = "slang";
      tag = "v12.3";
      hash = "sha256-NX0F7l4ECgtuubnW40kQndPF0nU5Tl5uX6zh3WafDlo=";
    };
  })
else prev.sv-lang
