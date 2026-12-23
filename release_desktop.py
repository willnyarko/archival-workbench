"""Package and sign a complete Workbench desktop release locally. Never uploads files."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from zipfile import ZIP_DEFLATED, ZipFile

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

from workbench_updates import NAME, RELEASES, TARGETS, VERSION, filename, release
from workbench_updates.bundle import Bundle

ROOT = Path(__file__).resolve().parent


def package(folder, out, target, public_key):
    bundle = Bundle(folder, target, public_key).in_slot(folder / target)
    bundle.check(VERSION)
    record = json.loads((bundle.resources / "build.json").read_bytes())
    common = {name: digest for name, digest in record["sha256"].items()
              if name.startswith(("application/", "routes/"))}
    if not all(name in common for name in (
        "application/main.py", "application/workbench_updates/launcher.py",
        "application/label_generator/pipeline.py", "routes/yale-custom/templates/yale-custom-template.csv",
        "routes/aspace-native/templates/native-importer-template.csv",
    )):
        raise ValueError("Incomplete Workbench application or routes")
    if (bundle.resources / "requirements.lock").read_bytes() != (ROOT / "requirements.lock").read_bytes():
        raise ValueError("Build does not use the current dependency lock")
    path = out / filename(target)
    with ZipFile(path, "x", compression=ZIP_DEFLATED) as zip_file:
        for file in sorted(bundle.root.rglob("*")):
            if file.is_symlink():
                raise ValueError(f"Unexpected symlink in {target}")
            if file.is_file() and file.name != ".DS_Store":
                zip_file.write(file, file.relative_to(bundle.root.parent).as_posix())
    if path.stat().st_size > release.MAX_ARCHIVE:
        raise ValueError(f"Oversized package for {target}")
    subprocess.run([sys.executable, "-I", "-B", str(ROOT / "tests/package.py"),
                    target, str(bundle.root), str(path)], check=True)
    with path.open("rb") as stream:
        entry = {"name": path.name, "sha256": hashlib.file_digest(stream, "sha256").hexdigest()}
    return entry, common


def prepare(folder, destination, tag, notes, key):
    if tag != f"v{VERSION}" or not notes.strip():
        raise ValueError(f"Use tag v{VERSION} and provide release notes")
    if destination.exists():
        raise FileExistsError("Choose a new output folder")
    public_key = key.public_key().public_bytes_raw().hex()
    data = {"version": VERSION, "application": NAME, "url": f"{RELEASES}/tag/{tag}",
            "notes": notes.strip(), "files": {}}
    with tempfile.TemporaryDirectory(dir=destination.parent) as temporary:
        out = Path(temporary) / "assets"
        out.mkdir()
        first = None
        for target in TARGETS:
            entry, contents = package(folder, out, target, public_key)
            if first is not None and first != contents:
                raise ValueError("Workbench code, label engine or routes differ between builds")
            first = contents
            data["files"][target] = entry
        data["signature"] = key.sign(release.signed_bytes(data)).hex()
        manifest = out / "latest.json"
        manifest.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
        release.read_manifest(public_key, manifest)
        out.rename(destination)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--builds", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--tag", required=True)
    args = parser.parse_args()
    secret = os.environ.pop("ARCHIVAL_WORKBENCH_SIGNING_KEY", "")
    if not secret:
        parser.error("Set ARCHIVAL_WORKBENCH_SIGNING_KEY only for the signing command")
    key = Ed25519PrivateKey.from_private_bytes(bytes.fromhex(secret))
    prepare(args.builds, args.out, args.tag, (ROOT / "release-notes.txt").read_text(encoding="utf-8"), key)
    print(f"Verified and signed {len(TARGETS)} Workbench packages in {args.out}")
