# Advertise narrow supplemental types for editors. Never register a general
# data, directory, executable, archive or audiovisual handler.
{ pkgs }:
let
  inherit (pkgs) lib;
  types = builtins.fromJSON (builtins.readFile ./text-types.json);
  names = builtins.attrNames types;
  id = name: "org.workstation.source.${name}";
  plist = lib.generators.toPlist { escape = true; } {
    CFBundleIdentifier = "org.workstation.source";
    CFBundleExecutable = "Source";
    CFBundleName = "Source in Code";
    CFBundlePackageType = "APPL";
    CFBundleVersion = "1";
    LSUIElement = true;
    SourceExtensions = names;
    UTImportedTypeDeclarations = map (name: {
      UTTypeIdentifier = id name;
      UTTypeDescription = types.${name};
      UTTypeConformsTo = [ "public.plain-text" ];
      UTTypeTagSpecification."public.filename-extension" = [ name ];
    }) names;
    CFBundleDocumentTypes = [{
      CFBundleTypeName = "Source document";
      CFBundleTypeRole = "Viewer";
      LSHandlerRank = "Alternate";
      LSItemContentTypes = map id names;
    }];
  };
  mime = name: "text/x-workstation-${name}";
  block = name: ''
    <mime-type type="${mime name}">
      <comment>${lib.escapeXML types.${name}}</comment>
      <sub-class-of type="text/plain"/>
      <glob pattern="*.${name}" weight="30"/>
    </mime-type>
  '';
  xml = ''
    <?xml version="1.0" encoding="UTF-8"?>
    <mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">
      <!-- Give .ts source precedence without changing video/mp2t. -->
      <mime-type type="text/x-workstation-ts">
        <comment>TypeScript source</comment>
        <sub-class-of type="text/plain"/>
        <glob pattern="*.ts" weight="100"/>
      </mime-type>
      ${lib.concatMapStrings block names}
    </mime-info>
  '';
  app = pkgs.stdenvNoCC.mkDerivation {
    pname = "source-in-code";
    version = "1";
    src = ./Source.swift;
    dontUnpack = true;
    nativeBuildInputs = [ pkgs.swift pkgs.rcodesign ];
    buildPhase = ''
      swiftc -parse-as-library "$src" -framework AppKit -o Source
    '';
    installPhase = ''
      dir="$out/Applications/Source in Code.app/Contents"
      install -Dm755 Source "$dir/MacOS/Source"
      install -m644 ${pkgs.writeText "Info.plist" plist} "$dir/Info.plist"
    '';
    postFixup = ''
      rcodesign sign "$out/Applications/Source in Code.app"
    '';
  };
  linux = pkgs.runCommand "workstation-document-types" { nativeBuildInputs = [ pkgs.shared-mime-info pkgs.desktop-file-utils ]; } ''
    mkdir -p "$out/share/applications"
    install -Dm644 ${pkgs.writeText "workstation.xml" xml} "$out/share/mime/packages/workstation.xml"
    update-mime-database "$out/share/mime"
    cat > "$out/share/applications/workstation-source.desktop" <<EOF
    [Desktop Entry]
    Type=Application
    Name=Source in Code
    NoDisplay=true
    Exec=code -- %F
    MimeType=text/x-workstation-ts;${lib.concatMapStrings (n: mime n + ";") names}
    EOF
    desktop-file-validate "$out/share/applications/workstation-source.desktop"
    update-desktop-database "$out/share/applications"
  '';
in
assert builtins.all (name: builtins.match "[a-z0-9]+" name != null) names;
{
  inherit xml plist;
  package = if pkgs.stdenv.hostPlatform.isDarwin then app else linux;
}
