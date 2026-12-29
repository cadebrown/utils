# Optional upstream skills

Choose the skills you need by their frontmatter names. The default selection is empty. Each source is a complete, read-only skill directory, including its references. Install any required CLI separately. A skill grants no permissions.

```nix
let
  upstream = import ./agents/upstream { inherit pkgs; enable = [ "uv" "llvm" ]; };
in {
  home.file.".agents/skills/uv".source = upstream.sources.uv;
  home.file.".agents/skills/llvm".source = upstream.sources.llvm;
}
```

Use one owner per destination. If a plugin already supplies a skill, omit that name. Remove a selection and its link together to stop managing it. Reverting a pin restores the previous version on the next build and activation.

## Check the catalog

Run from the repository root with Nix's `nix-command` feature enabled.

```sh
nix eval --offline --json --file ./agents/upstream/test.nix
nix eval --offline --json --file ./agents/upstream/catalog.nix
```

The first command tests selection, errors and paths with a stand-in fetcher. The second lists descriptions, origins, commits, unpacked SHA-256 hashes, license evidence and skill directories. Evaluation makes no downloads. A build fetches one source archive per selected project when missing from the store.

To check the actual archives, run `python3 agents/upstream/verify.py` with Python 3.10 or newer. This explicitly fetches missing pins into the Nix store. It checks the declared hashes, entry points, license markers, local Markdown references and symlink boundaries. It lists helper scripts for review without invoking them. Inspect the license files and changed instructions yourself when updating a pin.

## Review an update

Open the origin at the proposed commit. Compare the selected directories and license files with the previous commit. A repository can supply several skills. Check each affected skill, including executable helpers and bundled references. Use the full commit ID and the hash returned by `nix store prefetch-file --json --unpack --name source "https://github.com/OWNER/REPO/archive/COMMIT.tar.gz"`. Update the matching entry in [catalog.nix](catalog.nix), rerun both checks and inspect the selected paths in your consumer before activation.

The Rust skill lives at the project root, so its source includes upstream's maintenance checks and an internal `CLAUDE.md` link to `AGENTS.md`. Docker's build helper builds and tags a local image. Its Compose helper validates the current project. These operations are separate from installation. The LLVM development guide assumes a build tree. Some compiler guides mention sibling skills that are outside this selection.
