# Select one editor. The Hub and editor use independent releases.
let
  editor = { version, revision, sha256 }: rec {
    inherit version revision sha256;
    name = "Unity/Hub/Editor/${version}/Unity";
    standaloneName = "Unity/Unity-${version}/Unity";
    id = "com.unity3d.UnityEditor5.x";
    team = "9QW8UQUTAA";
    build = version;
    shortVersion = "Unity version ${version}";
    # The distribution choice is versioned. The payload receipt is not.
    receipt = { inherit id; version = "0"; role = "alternative"; };
    choiceId = "${id}-${version}";
    format = "pkg";
    pkg = "Unity-${version}.pkg";
    url = "https://download.unity3d.com/download_unity/${revision}/MacEditorInstallerArm64/${pkg}";
  };
in {
  stable = editor {
    version = "6000.7.1f1";
    revision = "d6f3d73be958";
    sha256 = "cb0572faf244ae2151fbe31b4783b618a31b0baa1a66baff0e523abf70632ba4";
  };
  "7-beta" = editor {
    version = "7000.0.0b2";
    revision = "60b2a45256de";
    sha256 = "7d22613379270484f9f203aec6b565fd2e05886ee4014198d68f91b626198610";
  };
}
