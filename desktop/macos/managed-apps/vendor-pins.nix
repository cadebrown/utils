# SHA-256 is mandatory even when the vendor publishes only a rolling URL.
{
  ollama = {
    name = "Ollama"; id = "com.electron.ollama"; team = "3MU9H2V9Y9";
    version = "0.40.26"; format = "zip";
    url = "https://github.com/ollama/ollama/releases/download/v0.40.26/Ollama-darwin.zip";
    sha256 = "307d687c55c9272cf3e67ed1cd5b66c8f567c10524e88bbcedccb5bd0fe0e2d6";
  };
  etcher = {
    name = "Etcher"; id = "io.balena.etcher"; team = "66H43P8FRG";
    version = "2.1.12"; format = "zip";
    url = "https://github.com/balena-io/etcher/releases/download/v2.1.12/Etcher-darwin-arm64-2.1.12.zip";
    sha256 = "30c106ba545e63580599e0ab5cc8392f83fff6a5365ada78f812e2ee425ca100";
    previousName = "balenaEtcher";
  };
  unarchiver = {
    name = "The Unarchiver"; id = "com.macpaw.site.theunarchiver"; team = "S8EX82NJP6";
    version = "4.3.9"; build = "147"; format = "dmg";
    url = "https://dl.devmate.com/com.macpaw.site.theunarchiver/TheUnarchiver.dmg";
    sha256 = "2fe8118d085d6389f46b5cf64d68853d3168d7783890c659ef8bb476b025dd50";
  };
  drive = {
    name = "Google Drive"; id = "com.google.drivefs"; team = "EQHXZ8M8AV";
    version = "135.0"; build = "135.0.1"; format = "dmg";
    url = "https://dl.google.com/drive-file-stream/GoogleDrive.dmg";
    sha256 = "89e918044e3060ce26b42d029f5c998a22f0dbd75ce64d0f60dc6873a15b4092";
    pkg = "GoogleDrive.pkg";
  };
  automounter = {
    name = "AutoMounter"; id = "nz.co.pixeleyes.AutoMounter"; team = "UKWABN4MGL";
    version = "1.14.1"; build = "215"; format = "dmg";
    url = "https://www.pixeleyes.co.nz/automounter/AutoMounter.dmg";
    sha256 = "40d6b4aebe4f4b363cc5028e3d6992dcde78b55bedd670fed803a887d5bfb7da";
  };
  instantview = {
    name = "macOS InstantView"; id = "com.SMI-Inc.InstantView"; team = "JAGYSS7E9A";
    version = "4.8 R0004"; build = "26.10.22"; format = "zip";
    secondaryPaths = [ "~/Library/Application Support/InstantView/macOS InstantView.app" ];
    url = "https://www.siliconmotion.com/downloads/SM770/InstantView/Mac/macOS%20InstantViewV2NoIcon.zip";
    sha256 = "a8eab9a59fda149c35270b8ca467dad6f13f489b82c1ed0b13299440aac362b2";
  };
  unity-hub = {
    name = "Unity Hub"; id = "com.unity3d.unityhub"; team = "9QW8UQUTAA";
    version = "4.0.4"; format = "dmg";
    url = "https://public-cdn.cloud.unity3d.com/hub/prod/4.0.4/UnityHubSetup-4.0.4-arm64.dmg";
    sha256 = "b887609f33e7a055476c4691dab5d340b6108aea0798f8707ee9284f7a1b7906";
    cliId = "unity-darwin-arm64";
    cliHash = "d03879e4bd7ed934743bf6819c23062e8a7dfab5d4a62c373af3a395db4cb487";
  };
  unity-editor = {
    name = "Unity/Hub/Editor/6000.7.1f1/Unity"; id = "com.unity3d.UnityEditor5.x"; team = "9QW8UQUTAA";
    version = "6000.7.1f1"; build = "6000.7.1f1"; format = "pkg";
    shortVersion = "Unity version 6000.7.1f1";
    standaloneName = "Unity/Unity-6000.7.1f1/Unity";
    # The distribution choice is versioned. The payload receipt is not.
    receipt = { id = "com.unity3d.UnityEditor5.x"; version = "0"; role = "alternative"; };
    choiceId = "com.unity3d.UnityEditor5.x-6000.7.1f1";
    pkg = "Unity-6000.7.1f1.pkg";
    url = "https://download.unity3d.com/download_unity/d6f3d73be958/MacEditorInstallerArm64/Unity-6000.7.1f1.pkg";
    sha256 = "cb0572faf244ae2151fbe31b4783b618a31b0baa1a66baff0e523abf70632ba4";
  };
  steam = {
    name = "Steam"; id = "com.valvesoftware.steam"; team = "MXGJJ98X76";
    version = "6.0"; format = "dmg";
    url = "https://cdn.fastly.steamstatic.com/client/installer/steam.dmg";
    sha256 = "e1abfbaaa7be3e0f48a0e0d4c313233e05861b1d26af32830ddc838be88f2691";
    bootstrapOnly = true;
  };
  touchdesigner = {
    name = "TouchDesigner"; id = "ca.derivative.TouchDesigner"; team = "Z7MPGSMXH2";
    version = "2025.33550"; format = "dmg";
    url = "https://download.derivative.ca/TouchDesigner.2025.33550.arm64.dmg";
    sha256 = "239ebd201ac65622d49325424a7b0cdb47c3ff8258db79190ee2e0914e18e3cb";
  };
  fl-studio = {
    name = "FL Studio 2026"; id = "com.image-line.flstudio"; team = "N68WEP5ZZZ";
    version = "26.2.3.5744"; format = "dmg";
    build = "26.2.3.5744";
    receipt = { id = "com.Image-Line.pkg.26ONLINE"; version = "26.2.2"; };
    choiceId = "installer_choice_1";
    optionalComponent = {
      name = "FL Cloud Plugins"; id = "com.Image-Line.pkg.flcloud.plugins";
      choiceId = "installer_choice_2";
    };
    url = "https://install.image-line.com/flstudio/flstudio_mac_26.2.3.5744.dmg";
    sha256 = "3132acf5ee28dac474ec0d5c87995a148dfbb3412748d8a4887cea60d18f4fef";
    pkg = "Install FL Studio.pkg";
    pkgHash = "e3cb245926547ecfc7677d11db707551c9feae42dc63e3a66e911c1783b219ab";
  };
  cinema4d = {
    name = "Maxon Cinema 4D 2027/Cinema 4D"; id = "net.maxon.cinema4d"; team = "4ZY22YGXQG";
    version = "2027.1.1"; format = "dmg";
    url = "https://mx-app-blob-prod.maxon.net/mx-package-production/installer/macos/maxon/cinema4d/releases/2027.1.1/Cinema4D_2027_2027.1.1_Mac.dmg";
    sha256 = "a3cf4dba1a826315793efddf47aa5647b18bd385a008ca3bb3706923eaa85e18";
    installerId = "net.maxon.cinema4d.installer";
    requires = [ "maxon-app" ];
    registration = "MaxonCinema4D2027.1.1.plist";
    buildPrefix = "2027_1_1_";
    shortVersion = "2027.1";
  };
  maxon-app = {
    name = "Maxon"; id = "net.maxon.app-manager"; team = "4ZY22YGXQG";
    version = "2027.1.1"; build = "2027.1.1"; format = "dmg";
    url = "https://mx-app-blob-prod.maxon.net/mx-package-production/website/macos/maxon/maxonapp/releases/2027.1.1/Maxon_App_2027.1.1_Mac.dmg";
    sha256 = "c5a201a3f91e72b3a61ffde5ff7d0bdffc30fc53dba475821f010ced1a94a1e1";
    installerId = "net.maxon.maxonapp.installer";
    signedDisk = true;
  };
}
