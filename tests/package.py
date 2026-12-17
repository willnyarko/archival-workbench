"""Read back the assembled resources, target executables and distribution ZIP."""

import argparse
import hashlib
import json
from pathlib import Path
import stat
import struct
from zipfile import ZipFile


def verify_zip(bundle, path, windows):
    files = {}
    directories = {bundle.name}
    for file in bundle.rglob("*"):
        name = bundle.name + "/" + file.relative_to(bundle).as_posix()
        assert not file.is_symlink(), f"Unexpected symlink in the bundle: {name}"
        if file.is_dir():
            directories.add(name)
        elif file.name != ".DS_Store":
            assert file.is_file(), f"Unexpected file type in the bundle: {name}"
            files[name] = file

    members = set()
    archived_files = set()
    with ZipFile(path) as archive:
        for info in archive.infolist():
            directory = info.is_dir()
            name = info.filename.removesuffix("/") if directory else info.filename
            assert (
                info.filename == info.orig_filename
                and "\\" not in name
                and ":" not in name
                and all(part not in ("", ".", "..") for part in name.split("/"))
            ), f"Unsafe ZIP member: {info.orig_filename!r}"
            assert name not in members, f"Duplicate ZIP member: {name}"
            members.add(name)

            mode = info.external_attr >> 16 if info.create_system == 3 else 0
            expected_type = stat.S_IFDIR if directory else stat.S_IFREG
            assert stat.S_IFMT(mode) in (0, expected_type), f"Unexpected ZIP member type: {name}"
            if directory:
                assert name in directories and info.file_size == 0, f"Unexpected ZIP directory: {name}"
                continue

            assert name in files, f"Unexpected ZIP file: {name}"
            file = files[name]
            archived_files.add(name)
            assert info.file_size == file.stat().st_size, f"ZIP file size differs: {name}"
            if not windows:
                assert mode & 0o111 == file.stat().st_mode & 0o111, f"ZIP executable mode differs: {name}"
            with archive.open(info) as member, file.open("rb") as assembled:
                assert hashlib.file_digest(member, "sha256").digest() == hashlib.file_digest(
                    assembled, "sha256"
                ).digest(), f"ZIP file contents differ: {name}"
    missing = files.keys() - archived_files
    assert not missing, f"Missing ZIP files: {', '.join(sorted(missing)[:5])}"
    return len(archived_files)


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
checked = verify_zip(bundle, args.archive, windows)
print(
    f"PASS {args.target}: {len(record['sha256'])} source and processor files, target binaries, "
    f"and {checked} matching ZIP files."
)
