"""Build a local, offline reference from Nix outputs, without executing packages."""

import hashlib
import json
import re
import sys
from pathlib import Path

# Authored offline examples. Include only commands discovered in this build.
# Never turn upstream metadata into runnable instructions.
EXAMPLES = {
    "rg": "printf 'red\\nblue\\n' | rg -n blue",
    "jq": """printf '{"items":[1,2,3]}' | jq '.items | length'""",
    "python3": """python3 -I -c 'import statistics; print(statistics.median([2, 5, 8]))'""",
    "sqlite3": """sqlite3 :memory: 'SELECT sum(column1) FROM (VALUES (2),(5),(8));'""",
    "node": """node -p 'JSON.stringify([2,5,8].map(n => n*n))'""",
    "git": "git help -a",
    "cmake": "cmake --help-command target_link_libraries",
    "clang": "printf 'int main(void) { return 0; }' | clang -x c -fsyntax-only -",
    "llvm-config": "llvm-config --version --targets-built",
    "mlir-opt": "printf 'module {}' | mlir-opt --canonicalize",
    "ffmpeg": "ffmpeg -hide_banner -filters",
    "pandoc": "printf '# Heading' | pandoc -f markdown -t plain",
}
INPUTS = {
    "repository": "Repository snapshot",
    "archive": "Archive",
    "file": "Fixed file",
    "unknown": "Source or release archive",
}


def clean(value):
    return " ".join(value.split()) if isinstance(value, str) else ""


def identifier(value):
    if not re.fullmatch(r"[a-z0-9-]{1,63}", value):
        raise ValueError(f"invalid skill identifier {value!r}")
    return value


def save(file, text):
    file.parent.mkdir(parents=True, exist_ok=True)
    with file.open("x", encoding="utf-8") as output:
        output.write(text)


def skill(name, description, content):
    return (
        f"---\nname: {identifier(name)}\ndescription: {json.dumps(clean(description), ensure_ascii=False)}\n---\n\n"
        + content.rstrip()
        + "\n"
    )


def cli_links(roots):
    for root in roots:
        folder = Path(root) / "bin"
        if not folder.is_dir():
            continue
        for file in folder.iterdir():
            if file.name.startswith(".") or not file.is_file():
                continue
            if file.stat().st_mode & 0o111 and file.name.isprintable():
                yield file.name


def documents(record):
    for base in record["docs"]:
        for rel in (
            "share/doc",
            "share/man",
            "share/info",
            "share/gtk-doc",
            "share/examples",
            "doc",
        ):
            folder = Path(base) / rel
            if folder.is_dir() and any(folder.iterdir()):
                yield str(folder)
    if record.get("recipe") and Path(record["recipe"]).is_file():
        yield record["recipe"]


def manual_pages(docs):
    """Only inspect the standard section directories. Never follow a recursive tree."""
    for path in docs:
        root = Path(path)
        if root.name != "man" or not root.is_dir():
            continue
        for folder in root.iterdir():
            if not re.fullmatch(r"man[0-9nl][A-Za-z0-9]*", folder.name) or not folder.is_dir():
                continue
            for file in folder.iterdir():
                # A directory can also contain translated text and auxiliary files.
                page = re.fullmatch(
                    r"([A-Za-z0-9_+.:@-]+)\.([0-9nl][A-Za-z0-9]*)(?:\.(?:gz|bz2|xz|zst|lzma|Z))?",
                    file.name,
                )
                if page and file.is_file():
                    yield f"{page[1]}({page[2]})"


def document_label(path):
    if path.endswith(".nix"):
        return "Nix recipe"
    return {"man": "Manual directory", "info": "Info", "examples": "Examples"}.get(
        Path(path).name, "Documentation"
    )


def render(manifest, out):
    groups = manifest["groups"]
    packages = {}
    for record in manifest["packages"]:
        name = record["name"]
        if not re.fullmatch(r"[A-Za-z0-9_+.-]+", name) or name in {".", ".."}:
            raise ValueError(f"invalid package identifier {name!r}")
        if name in packages:
            raise ValueError(f"selected outputs need distinct package names: {name}")
        docs = sorted(set(documents(record)))
        commands = sorted(set(cli_links(record["bins"])))
        kind = record.get("inputKind") or ("unknown" if record.get("hasInput") else None)
        if kind is not None and kind not in INPUTS:
            raise ValueError("Unexpected input type")
        packages[name] = {
            "version": clean(record["version"]),
            "description": clean(record["description"]),
            "hasInput": kind is not None,
            "inputKind": kind,
            "hasBinary": record.get("hasBinary", False),
            "homepage": clean(record["homepage"]) or None,
            "commands": commands,
            "docs": docs,
            "manualPages": sorted(set(manual_pages(docs))),
            "examples": [EXAMPLES[cmd] for cmd in commands if cmd in EXAMPLES],
        }

    skills = set()
    for name, item in sorted(packages.items()):
        stem = "tool-" + re.sub("[^a-z0-9]+", "-", name.lower()).strip("-")
        if stem in skills or len(stem) > 63 or stem == "tool-":
            stem = (
                stem[:53].rstrip("-")
                + "-"
                + hashlib.sha256(name.encode()).hexdigest()[:8]
            )
        skills.add(stem)
        folder = out / "tools" / stem
        item["skill"] = str(folder / "SKILL.md")
        owners = [k for k, group in groups.items() if name in group["packages"]]
        commands = item["commands"]
        label = f"{name} {item['version']}".strip()
        desc = (
            (f"Find commands and references for {name}. " + item["description"])
            if item["description"]
            else f"Locate the {name} package, its commands and local references"
        )
        guide = [
            f"# {label}",
            "",
            item["description"],
            "",
            "Available in " + ", ".join(
                f"[{key}](../../groups/{identifier(groups[key]['skill'])}/SKILL.md)" for key in owners
            ) + ".",
            "",
        ]
        if commands:
            guide += [
                "Check the active command path and project overrides before relying on the packaged version.",
                "",
                "[Executable names](commands.md)",
                "",
            ]
            save(folder / "commands.md", "".join(f"- `{cmd}`\n" for cmd in commands))
        else:
            guide += [
                "No executable was found in the selected bin outputs. Check for an application bundle, library or data files.",
                "",
            ]
        if item["examples"]:
            guide += ["## Try locally", "", "```sh", *item["examples"], "```", ""]
        if item["manualPages"]:
            pages = item["manualPages"]
            guide += [
                f"[{len(pages)} indexed manual pages](manuals.md)",
                "",
                ", ".join(f"`{p}`" for p in pages[:8]) + (" …" if len(pages) > 8 else ""),
                "",
            ]
            save(folder / "manuals.md", f"# {label} manual pages\n\n" +
                 "".join(f"- `{p}`\n" for p in pages))
        if item["docs"]:
            guide += ["## Installed references", ""] + [
                f"- {document_label(doc)} · `{doc}`" for doc in item["docs"]
            ]
        if item["hasBinary"]:
            guide += ["", "The package metadata reports prebuilt components."]
        if item["hasInput"]:
            guide += [
                "",
                f"{INPUTS[item['inputKind']]} · look up `{name}` in the profile’s `packageInputs`.",
                "Retrieving it may require a download. A binary archive may not contain source code.",
            ]
        if item["homepage"]:
            guide += ["", f"[Upstream reference]({item['homepage']})"]
        save(Path(item["skill"]), skill(stem, desc[:640], "\n".join(guide)))

    index = {}
    for key, group in sorted(groups.items()):
        folder = out / "groups" / identifier(group["skill"])
        selected = group["packages"]
        index[key] = {k: group[k] for k in ("description", "packages", "external")}
        index[key]["workflow"] = clean(group["workflow"])
        rows = [f"# Commands in {key}", ""]
        for name in selected:
            item = packages[name]
            label = f"{name} {item['version']}".strip()
            commands = ", ".join(f"`{c}`" for c in item["commands"]) or "No bin entries"
            rows.append(f"- [{label}]({item['skill']}) — {commands}")
        save(folder / "commands.md", "\n".join(rows) + "\n")
        text = [
            f"# {key}",
            "",
            group["workflow"],
            "",
            "[Commands and package guides](commands.md)",
            "",
            (
                f"Use `setup tools --group {key} --commands` to check executable names. "
                f"Use `setup tools --group {key} --docs` to locate installed manuals and package guides."
            ),
        ]
        if group["external"]:
            text += ["", "## Verify separately", ""] + [
                "- " + x for x in group["external"]
            ]
        save(
            folder / "SKILL.md",
            skill(group["skill"], group["description"], "\n".join(text)),
        )

    catalog = {"schemaVersion": 1, "groups": index, "packages": packages}
    save(
        out / "catalog.json",
        json.dumps(catalog, ensure_ascii=False, sort_keys=True) + "\n",
    )


if __name__ == "__main__":
    render(json.loads(Path(sys.argv[1]).read_text()), Path(sys.argv[2]))
