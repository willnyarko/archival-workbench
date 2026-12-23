"""Archival Workbench desktop identity. Shared by the builder and the installed app."""

NAME = "Archival Workbench"
VERSION = "0.3.0"
TARGETS = {
    "mac-arm64": "aarch64-apple-darwin",
    "mac-x64": "x86_64-apple-darwin",
    "windows-x64": "x86_64-pc-windows-msvc",
}
PROTOCOL = 1
RELEASES = "https://github.com/willnyarko/archival-workbench/releases"
FEED = RELEASES + "/latest/download/latest.json"


def filename(target):
    if target not in TARGETS:
        raise ValueError("Unsupported Archival Workbench target")
    return f"Archival-Workbench-{target}.zip"
