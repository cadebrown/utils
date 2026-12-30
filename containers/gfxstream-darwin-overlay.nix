# Compatibility fix for gfxstream 0.1.2's macOS IOSurface conversion.
final: prev:
prev.lib.optionalAttrs prev.stdenv.hostPlatform.isDarwin {
  gfxstream = prev.gfxstream.overrideAttrs (old: prev.lib.optionalAttrs (old.version == "0.1.2") {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace host/gl/glestranslator/EGL/MacNative.m \
        --replace-fail 'IOSurfaceRef* surface = (IOSurfaceRef*)iosurface;' \
                       'IOSurfaceRef surface = (IOSurfaceRef)iosurface;'
    '';
  });
}
