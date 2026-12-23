"""Paths inside the two Workbench bundle layouts and the verified update staging area."""

from __future__ import annotations

from dataclasses import dataclass
import json
import os
from pathlib import Path
import shutil
import stat
import subprocess
from zipfile import ZipFile

from . import NAME, release


@dataclass(frozen=True)
class Bundle:
    root: Path
    target: str
    key: str

    @property
    def windows(self):
        return self.target == "windows-x64"

    @property
    def resources(self):
        return self.root / ("resources" if self.windows else "Contents/Resources")

    @property
    def python(self):
        return self.resources / ("python/python.exe" if self.windows else "python/bin/python3.12")

    @property
    def main(self):
        return self.resources / "application/main.py"

    def in_slot(self, slot):
        return Bundle(slot / (NAME if self.windows else NAME + ".app"), self.target, self.key)

    def check(self, version):
        record = json.loads((self.resources / "build.json").read_bytes())
        release.validate_build(record, self.target, version, self.key)
        commands = [self.python, self.resources / "processors/jre/bin" / ("java.exe" if self.windows else "java"),
                    self.root / (NAME + ".exe" if self.windows else "Contents/MacOS/" + NAME)]
        if self.windows:
            commands.append(self.python.with_name("pythonw.exe"))
        if not all(p.is_file() and (self.windows or os.access(p, os.X_OK)) for p in commands):
            raise ValueError("Missing Workbench launcher or processor")
        if not self.main.is_file() or not (self.resources / "application/index.html").is_file():
            raise ValueError("Missing Workbench interface")


def extract(archive, bundle):
    """Extract one signed application into a new slot without following archive links."""
    with ZipFile(archive) as source:
        entries = source.infolist()
        if len(entries) > 50000 or sum(e.file_size for e in entries) > 2 * 1024**3:
            raise ValueError("Package exceeds the allowed size")
        seen = set()
        for item in entries:
            name = item.filename
            parts = name.split("/")
            mode = item.external_attr >> 16
            if (item.orig_filename != name or parts[0] != bundle.root.name or len(parts) < 2
                    or "\\" in name or ":" in name or name.casefold() in seen
                    or any(s in ("", ".", "..") or s.endswith((" ", ".")) for s in parts)
                    or stat.S_IFMT(mode) not in (0, stat.S_IFREG)):
                raise ValueError("Invalid Workbench ZIP member")
            seen.add(name.casefold())
            path = bundle.root.joinpath(*parts[1:])
            path.parent.mkdir(parents=True, exist_ok=True)
            with source.open(item) as src, path.open("xb") as dest:
                shutil.copyfileobj(src, dest)
            if not bundle.windows and mode & 0o111:
                path.chmod(0o755)


def probe(bundle, version):
    """Check the new interpreter and native dependencies before closing the current window."""
    bundle.check(version)
    script = (
        "import sys; sys.path.insert(0, sys.argv[1]); "
        "from bridge import Desktop; import certifi, webview; "
        "from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey; "
        "from workbench_updates import VERSION; print(VERSION)"
    )
    result = subprocess.run(
        [str(bundle.python), "-I", "-B", "-c", script, str(bundle.main.parent)],
        stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        timeout=60, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
    )
    if result.returncode or result.stdout.strip() != version.encode():
        raise ValueError("Updated Workbench cannot load")
