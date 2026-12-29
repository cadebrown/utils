# Skill ownership audit

`setup agents skills` compares the selected skill names in the installed catalog
with the supported skill roots under `HOME`. Pass `--from catalog.json` to inspect
a candidate catalog and repeat `--root .agents` (or another supported root) to
limit the report. `--json` emits a versioned report. The default checks all
supported roots; a repeated root is counted once.

For each selected skill, `store` means its marker resolves into `/nix/store`;
`unmanaged` means a marker exists elsewhere, without asserting who owns it.
`missing-file`, `collision`, `dangling`, `absent`, and `unreadable` indicate
conditions to investigate before installation. Aliases identify roots resolving
to the same skills directory. Other entries are counted without reporting their
names. The report never prints skill contents, catalog descriptions, local paths,
or symlink targets. It does not read skill contents, modify files, or recommend
removing old copies. A nonzero exit reports an incomplete or collision-risk
inspection; it is not an instruction to clean up.
