"""Read back the assembled resources, target executables and distribution ZIP."""

import argparse
import hashlib
import json
from pathlib import Path
import struct
from zipfile import ZipFile

p = argparse.ArgumentParser()
p.add_argument("target", choices=("mac-arm64", "mac-x64", "windows-x64"))
p.add_argument("bundle", type=Path)
p.add_argument("archive", type=Path)
args = p.parse_args()
windows = args.target == "windows-x64"
bundle = args.bundle.resolve()
resources = bundle / ("resources" if windows else "Contents/Resources")
record = json.loads((resources / "build.json").read_text())
assert record["target"] == args.target
for rel, wanted in record["sha256"].items():
    assert hashlib.sha256((resources / rel).read_bytes()).hexdigest() == wanted, rel
assert not any(resources.rglob("yale_archival_workbench"))
assert not (resources / "application/label_generator/service").exists()
if windows:
    launcher = bundle / "Archival Workbench.exe"
    for path in (launcher, resources / "python/pythonw.exe", resources / "processors/jre/bin/java.exe"):
        with path.open("rb") as stream:
            assert stream.read(2) == b"MZ", path
            stream.seek(0x3C)
            pe = int.from_bytes(stream.read(4), "little")
            stream.seek(pe)
            assert stream.read(6) == b"PE\0\0\x64\x86", path
    with ZipFile(launcher) as executable:
        compile(executable.read("__main__.py"), "__main__.py", "exec")
    assert b"#!<launcher_dir>\\resources\\python\\pythonw.exe -I -B" in launcher.read_bytes()
else:
    cpu = 0x0100000C if args.target == "mac-arm64" else 0x01000007
    for path in (resources / "python/bin/python3.12", resources / "processors/jre/bin/java"):
        with path.open("rb") as stream:
            magic, machine = struct.unpack("<II", stream.read(8))
            assert (magic, machine) == (0xFEEDFACF, cpu), path
with ZipFile(args.archive) as archive:
    assert archive.testzip() is None
    for file in bundle.rglob("*"):
        if file.is_file() and file.name != ".DS_Store":
            name = bundle.name + "/" + file.relative_to(bundle).as_posix()
            assert archive.getinfo(name).file_size == file.stat().st_size, name
print(
    f"PASS {args.target}: bundle inventory, target binaries, and ZIP contents. {len(record['sha256'])} source and processor files checked."
)
