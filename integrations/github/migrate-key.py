#!/usr/bin/env python3
"""Move a GitHub App key reference to a new 1Password item, with preflight."""
import argparse
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile


class MigrationError(Exception):
    pass


def command(args, data=None):
    try:
        p = subprocess.run(args, input=data, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
    except OSError as exc:
        raise MigrationError("Cannot run required command") from exc
    if p.returncode:
        raise MigrationError("1Password command failed; check sign-in and vault access")
    return p.stdout


def op_json(args):
    try:
        return json.loads(command(["op", *args, "--format", "json"]))
    except (ValueError, UnicodeDecodeError) as exc:
        raise MigrationError("1Password returned invalid JSON") from exc


def unique_object(pairs):
    out = {}
    for key, value in pairs:
        if key in out:
            raise MigrationError("Duplicate JSON keys are not supported")
        out[key] = value
    return out


def read_regular(path, protected):
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
        with os.fdopen(fd, "rb") as f:
            metadata = os.fstat(f.fileno())
            if not stat.S_ISREG(metadata.st_mode) or metadata.st_uid != os.geteuid():
                raise MigrationError("Input must be a regular file owned by the current user")
            if protected and metadata.st_mode & 0o077:
                raise MigrationError("Source key must not be accessible by group or others")
            data = f.read(1024 * 1024 + 1)
            if len(data) > 1024 * 1024:
                raise MigrationError("Input file is too large")
            return data, metadata
    except OSError as exc:
        raise MigrationError("Cannot safely open an input file") from exc


def outside_git(path):
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    env["LC_ALL"] = "C"
    try:
        p = subprocess.run(["git", "-C", str(path.parent), "rev-parse", "--is-inside-work-tree"], stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env, check=False)
    except OSError as exc:
        raise MigrationError("Git is required to check the source location") from exc
    if p.returncode == 0 or p.returncode != 128 or b"not a git repository" not in p.stderr:
        raise MigrationError("Source key must be outside a Git checkout")


def key_span(text):
    """Find the top-level key value while preserving all other config bytes."""
    decoder = json.JSONDecoder(object_pairs_hook=unique_object)
    def ws(i):
        while i < len(text) and text[i] in " \t\r\n":
            i += 1
        return i
    i = ws(0)
    if i == len(text) or text[i] != "{":
        raise MigrationError("Config must be a JSON object")
    i = ws(i + 1)
    while i < len(text) and text[i] != "}":
        name, i = decoder.raw_decode(text, i)
        i = ws(i)
        if not isinstance(name, str) or i == len(text) or text[i] != ":":
            raise MigrationError("Invalid config JSON")
        start = ws(i + 1)
        _, end = decoder.raw_decode(text, start)
        if name == "key":
            return start, end
        i = ws(end)
        if i < len(text) and text[i] == ",":
            i = ws(i + 1)
        else:
            break
    raise MigrationError("Config has no key object")


def run(config_path, vault, title, apply):
    if not vault or not title.strip() or any(ch in vault + title for ch in "\n\r\x00"):
        raise MigrationError("Vault and title must be nonempty")
    original, metadata = read_regular(config_path, False)
    try:
        text = original.decode("utf-8")
        config = json.loads(text, object_pairs_hook=unique_object)
        start, end = key_span(text)
    except (ValueError, UnicodeDecodeError) as exc:
        raise MigrationError("Invalid config JSON") from exc
    if not isinstance(config, dict) or not isinstance(config.get("key"), dict) or set(config["key"]) != {"path"} or not isinstance(config["key"]["path"], str):
        raise MigrationError("Config must contain exactly one key.path source")
    source = Path(config["key"]["path"])
    if not source.is_absolute():
        raise MigrationError("Source key path must be absolute")
    outside_git(source)
    secret, _ = read_regular(source, True)
    try:
        secret_text = secret.decode("utf-8")
    except UnicodeDecodeError as exc:
        raise MigrationError("Source key must be UTF-8 text") from exc
    if not secret:
        raise MigrationError("Source key is empty")
    op_json(["whoami"])
    vault_info = op_json(["vault", "get", vault])
    vault_id = vault_info.get("id") if isinstance(vault_info, dict) else None
    if not isinstance(vault_id, str) or not vault_id.isalnum():
        raise MigrationError("1Password returned an invalid vault ID")
    items = op_json(["item", "list", "--vault", vault_id, "--include-archive"])
    if not isinstance(items, list) or any(not isinstance(item, dict) or not isinstance(item.get("title"), str) for item in items):
        raise MigrationError("1Password returned an invalid item list")
    if any(item["title"].casefold() == title.casefold() for item in items):
        raise MigrationError("An item with that title already exists in the vault")
    if not apply:
        print("Preflight passed. Dry run: no item created and config unchanged.")
        return
    template = {"category": "SECURE_NOTE", "title": title, "vault": {"id": vault_id}, "fields": [{"id": "signing_key", "label": "signing_key", "type": "CONCEALED", "value": secret_text}]}
    try:
        # A successful create can still have an invalid response: conservatively
        # report possible orphan even if decoding fails.
        result = json.loads(command(["op", "item", "create", "--vault", vault_id, "--format", "json", "-"], json.dumps(template).encode()))
        item_id = result.get("id") if isinstance(result, dict) else None
        created_vault = result.get("vault") if isinstance(result, dict) else None
        if not isinstance(item_id, str) or not item_id.isalnum() or not isinstance(created_vault, dict) or created_vault.get("id") != vault_id:
            raise MigrationError("1Password returned an invalid created item identity")
        reference = f"op://{vault_id}/{item_id}/signing_key"
        if command(["op", "read", "--no-newline", reference]) != secret:
            raise MigrationError("1Password round-trip did not match the source key")
        replacement = json.dumps({"op_reference": reference}, ensure_ascii=False)
        updated = (text[:start] + replacement + text[end:]).encode("utf-8")
        fd, temp = tempfile.mkstemp(prefix=".github-app-migrate-", dir=config_path.parent)
        try:
            with os.fdopen(fd, "wb") as f:
                os.fchmod(f.fileno(), stat.S_IMODE(metadata.st_mode))
                f.write(updated)
                f.flush()
                os.fsync(f.fileno())
            current, current_stat = read_regular(config_path, False)
            if current != original or (current_stat.st_dev, current_stat.st_ino, current_stat.st_mode) != (metadata.st_dev, metadata.st_ino, metadata.st_mode):
                raise MigrationError("Config changed during migration; refusing to overwrite it")
            os.replace(temp, config_path)
            temp = None
        finally:
            if temp is not None:
                os.unlink(temp)
    except (MigrationError, OSError, ValueError, UnicodeDecodeError) as exc:
        detail = str(exc) if isinstance(exc, MigrationError) else "I/O or response error"
        raise MigrationError(f"{detail}. Config was not switched. A new 1Password item may exist and needs manual review.") from exc
    print("Key verified in 1Password and config switched. Original key file retained.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, required=True)
    parser.add_argument("--vault", required=True, help="1Password vault ID or name")
    parser.add_argument("--title", required=True, help="Unique new item title")
    parser.add_argument("--apply", action="store_true", help="Create item and switch config after verification")
    args = parser.parse_args()
    try:
        run(args.config, args.vault, args.title, args.apply)
    except (MigrationError, OSError) as exc:
        print(str(exc), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
