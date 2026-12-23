"""Build and sign disposable Workbench fixtures for the three native CI jobs."""

import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import tempfile
from zipfile import ZipFile

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from release_desktop import prepare
from workbench_updates import TARGETS, VERSION

# Use the same portable runtimes on every rehearsal, irrespective of the build host.
PYTHON = "https://github.com/astral-sh/python-build-standalone/releases/download/20260414/"
JAVA = "https://github.com/adoptium/temurin21-binaries/releases/download/jdk-21.0.13.1%2B2/"
RUNTIMES = {
    "mac-arm64": (
        "aarch64-apple-darwin", "38f71c324ae14ee5ef844c62e06b6faa5ba3040c898b4c1d03b8b6e88794356b",
        "aarch64_mac", "848feb1906c7de79de4f8391636042193fbd46eff86e26299506c4656f62c260",
    ),
    "mac-x64": (
        "x86_64-apple-darwin", "bf9e2eb4834272cae196e4a8473d48f15878114cedbc278fe53cd85ab28dc0ed",
        "x64_mac", "10cee6ba4cd83fd4613a3f0bb3ef9dddd68c68d5f3ccfcc7e456707c9e1eafe0",
    ),
    "windows-x64": (
        "x86_64-pc-windows-msvc", "d785d2e901a8194dcdb8c23c2b37a46ed84fdc04e87398dc5b832644330de71e",
        "x64_windows", "e15ee1e54a5a3b38027a09cedfa87bc3348d7dd3ce50866dd3d9671d7fffc6c1",
    ),
}


def unpack(url, expected, destination, algorithm="sha256"):
    """Check the upstream archive before extracting into a fresh directory."""
    destination.mkdir()
    archive = destination / "download"
    subprocess.run([
        "curl", "--proto", "=https", "--proto-redir", "=https", "--fail", "--silent",
        "--show-error", "--location", "--retry", "3", "--max-time", "180",
        "--output", str(archive), url,
    ], check=True)
    with archive.open("rb") as stream:
        if hashlib.file_digest(stream, algorithm).hexdigest() != expected:
            raise ValueError(f"Unexpected digest for {url}")
    if url.endswith(".zip"):
        with ZipFile(archive) as bundle:
            bundle.extractall(destination)
    else:
        with tarfile.open(archive) as bundle:
            bundle.extractall(destination, filter="data")
    archive.unlink()


def processors(work):
    saxon = work / "saxon"
    unpack("https://github.com/Saxonica/Saxon-HE/releases/download/SaxonHE12-5/SaxonHE12-5J.zip",
           "35a46728792bd4cec2fc262d48777b4c79b5cdeef03d2981e3a64ecb3a19f716", saxon)
    # build.py consumes a single directory of JARs.
    jars = work / "jars"
    jars.mkdir()
    shutil.copy2(saxon / "saxon-he-12.5.jar", jars)
    for name in ("xmlresolver-5.2.2.jar", "xmlresolver-5.2.2-data.jar"):
        shutil.copy2(saxon / "lib" / name, jars)
    unpack("https://archive.apache.org/dist/xmlgraphics/fop/binaries/fop-2.11-bin.tar.gz",
           "47f26517cdb514415e584a804763a5b81b8f178279d921c73b9c0a6a179f3cfc"
           "13ac2071a2085277158b336ad9c84e40a86358aa235da82a8f7ef4e83b994b16",
           work / "apache", "sha512")
    return jars, work / "apache/fop-2.11/fop"


def build(work, output):
    saxon, fop = processors(work)
    key = Ed25519PrivateKey.generate()
    public = key.public_key().public_bytes_raw().hex()
    for target in TARGETS:
        triple, py_hash, jre, jre_hash = RUNTIMES[target]
        runtime = work / target
        runtime.mkdir()
        unpack(PYTHON + f"cpython-3.12.13%2B20260414-{triple}-install_only_stripped.tar.gz",
               py_hash, runtime / "cpython")
        windows = target == "windows-x64"
        ext = "zip" if windows else "tar.gz"
        unpack(JAVA + f"OpenJDK21U-jre_{jre}_hotspot_21.0.13.1_2.{ext}", jre_hash, runtime / "java")
        java = runtime / "java/jdk-21.0.13.1+2-jre"
        subprocess.run([
            sys.executable, ROOT / "build.py", "--target", target, "--output", work / "builds" / target,
            "--python-home", runtime / "cpython/python", "--java-home", java if windows else java / "Contents/Home",
            "--saxon-dir", saxon, "--fop-dir", fop, "--update-public-key", public,
        ], check=True)
    notes = (ROOT / "release-notes.txt").read_text(encoding="utf-8")
    prepare(work / "builds", output, f"v{VERSION}", notes, key)
    return public


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if args.out.exists():
        parser.error("Choose a new output directory")
    with tempfile.TemporaryDirectory() as tmp:
        public_key = build(Path(tmp), args.out.resolve())
    # Only the one-run public key crosses jobs, independently of the artifact.
    if "GITHUB_OUTPUT" in os.environ:
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as stream:
            print(f"public_key={public_key}", file=stream)
    else:
        print(f"Rehearsal public key: {public_key}")
