"""Assemble a self-contained Workbench from the maintained archival rules and processor distributions."""

import argparse
import hashlib
import json
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile
from zipfile import ZipFile, ZIP_DEFLATED

from workbench_updates import NAME, VERSION, TARGETS, release

ROOT = Path(__file__).resolve().parent
LABEL_FILES = (
    "__init__.py",
    "content.py",
    "validation.py",
    "pipeline.py",
    "cli_core",
    "config",
    "projections",
    "lrr/box_format.py",
)


def copy(source, destination):
    destination.parent.mkdir(parents=True, exist_ok=True)
    if source.is_dir():
        shutil.copytree(
            source, destination, ignore=shutil.ignore_patterns("__pycache__", "*.pyc", ".DS_Store")
        )
    else:
        shutil.copy2(source, destination)


def assemble(args, stage):
    windows = args.target == "windows-x64"
    if windows:
        top = stage / NAME
        resources = top / "resources"
    else:
        top = stage / (NAME + ".app")
        resources = top / "Contents/Resources"
    app = resources / "application"
    for file in (
        "main.py",
        "workflow.py",
        "bridge.py",
        "index.html",
        "style.css",
        "ui.js",
        "schema-report.xsl",
    ):
        copy(ROOT / file, app / file)
    for file in ("__init__.py", "bundle.py", "channel.py", "launcher.py", "release.py"):
        copy(ROOT / "workbench_updates" / file, app / "workbench_updates" / file)
    for file in LABEL_FILES:
        copy(args.labels / "label_generator" / file, app / "label_generator" / file)
    for route in ("yale-custom", "aspace-native"):
        for directory in ("src", "templates"):
            copy(args.routes / route / directory, resources / "routes" / route / directory)
    processors = resources / "processors"
    copy(args.java_home, processors / "jre")
    for jar in args.saxon_dir.glob("*.jar"):
        copy(jar, processors / "saxon" / jar.name)
    for part in ("build", "lib"):
        jars = list((args.fop_dir / part).glob("*.jar"))
        if not jars:
            raise ValueError(f"Missing Apache FOP jars in {args.fop_dir / part}")
        for jar in jars:
            copy(jar, processors / "fop" / part / jar.name)
    if not list((processors / "saxon").glob("*.jar")):
        raise ValueError("Select the folder containing Saxon-HE and its XML resolver jars.")
    # Isolate the interpreter from the build host and resolve target-specific wheels from the lock.
    site = "Lib/site-packages" if windows else "lib/python3.12/site-packages"
    shutil.copytree(
        args.python_home,
        resources / "python",
        symlinks=False,
        ignore=shutil.ignore_patterns(
            "site-packages",
            "__pycache__",
            "*.pyc",
            "*.pdb",
            "idlelib",
            "ensurepip",
            "test",
            ".DS_Store",
            "include",
            "libs",
            "pkgconfig",
            "Scripts",
            "tkinter",
            "_tkinter*",
            "tcl",
            "tcl[89]*",
            "tk[89]*",
            "itcl*",
            "thread3.*",
            "libtcl*",
            "libtk*",
            "tcl*.dll",
            "tk*.dll",
        ),
    )
    subprocess.run(
        [
            "uv",
            "pip",
            "install",
            "--only-binary", "cryptography",
            "--only-binary", "cffi",
            "--target",
            str(resources / "python" / site),
            "--python-version",
            "3.12",
            "--python-platform",
            TARGETS[args.target],
            "-r",
            str(ROOT / "requirements.lock"),
        ],
        check=True,
    )
    if windows:
        # The standard pip GUI launcher resolves the interpreter relative to its own executable.
        import io

        launcher = next(args.python_home.glob("Lib/site-packages/pip/_vendor/distlib/w64.exe"), None)
        if not launcher:
            raise ValueError("Use a Windows CPython distribution with the pip distlib GUI launcher.")
        script = (
            "import runpy, sys\nfrom pathlib import Path\n"
            "runpy.run_path(str(Path(sys.argv[0]).resolve().parent/'resources/application/main.py'), run_name='__main__')\n"
        )
        copy(launcher.parent / "LICENSE.txt", resources / "licenses/distlib.txt")
        zipped = io.BytesIO()
        with ZipFile(zipped, "w", ZIP_DEFLATED) as entries:
            entries.writestr("__main__.py", script)
        (top / (NAME + ".exe")).write_bytes(
            launcher.read_bytes()
            + b"#!<launcher_dir>\\resources\\python\\pythonw.exe -I -B\n"
            + zipped.getvalue()
        )
    else:
        binary = top / "Contents/MacOS" / NAME
        binary.parent.mkdir(parents=True)
        binary.write_text(
            '#!/bin/sh\nroot="$(cd "$(dirname "$0")/../Resources" && pwd)"\n'
            'exec "$root/python/bin/python3.12" -I -B "$root/application/main.py" "$@"\n'
        )
        binary.chmod(0o755)
        (top / "Contents/Info.plist").write_bytes(
            plistlib.dumps(
                {
                    "CFBundleName": NAME,
                    "CFBundleExecutable": NAME,
                    "CFBundlePackageType": "APPL",
                    "CFBundleIdentifier": "io.archivalworkbench.desktop",
                    "CFBundleShortVersionString": VERSION,
                    "CFBundleVersion": VERSION,
                    "NSHighResolutionCapable": True,
                }
            )
        )
    inventory = {}
    for directory in ("application", "routes", "processors"):
        for file in sorted((resources / directory).rglob("*")):
            if file.is_file():
                inventory[file.relative_to(resources).as_posix()] = hashlib.sha256(
                    file.read_bytes()
                ).hexdigest()
    copy(ROOT / "requirements.lock", resources / "requirements.lock")
    record = {
        "application": NAME, "version": VERSION, "target": args.target, "sha256": inventory,
        "update": release.settings(args.update_public_key) if args.update_public_key is not None else None,
    }
    (resources / "build.json").write_text(json.dumps(record, indent=2), encoding="utf-8")
    return top


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--target", choices=TARGETS, required=True)
    for option in ("python-home", "java-home", "saxon-dir", "fop-dir", "output"):
        parser.add_argument("--" + option, required=True, type=Path)
    parser.add_argument("--routes", type=Path, default=ROOT / "routes")
    parser.add_argument(
        "--labels", type=Path, default=ROOT
    )
    parser.add_argument("--update-public-key", help="Workbench Ed25519 public key, 64 lowercase hex digits")
    args = parser.parse_args()
    if args.update_public_key is not None:
        try:
            release.settings(args.update_public_key)
        except ValueError as exc:
            parser.error(str(exc))
    args.output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=args.output) as temporary:
        top = assemble(args, Path(temporary))
        target = args.output / top.name
        if target.exists():
            raise SystemExit(f"Build destination already exists: {target}. Choose an empty output folder.")
        top.rename(target)
        print(target)


if __name__ == "__main__":
    main()
