"""Authenticate the Workbench release before trusting notes, version or package hashes."""

from __future__ import annotations

import hashlib
import json
from pathlib import Path
import re
import ssl
from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, HTTPSHandler, Request, build_opener

from . import FEED, NAME, PROTOCOL, RELEASES, TARGETS, filename

MAX_MANIFEST = 64 * 1024
MAX_ARCHIVE = 512 * 1024 * 1024
HEX = re.compile(r"[0-9a-f]{64}")


def version_number(text):
    if not re.fullmatch(r"(?:0|[1-9][0-9]{0,8})(?:[.](?:0|[1-9][0-9]{0,8})){2}", text):
        raise ValueError("Expected a stable Workbench version")
    return tuple(map(int, text.split(".")))


def settings(key):
    if not isinstance(key, str) or not HEX.fullmatch(key):
        raise ValueError("Expected the Workbench Ed25519 public key as 64 lowercase hex digits")
    return {"url": FEED, "public_key": key, "protocol": PROTOCOL}


def validate_build(record, target, version, key):
    if (target not in TARGETS or record.get("application") != NAME or record.get("target") != target
            or record.get("version") != version or record.get("update") != settings(key)):
        raise ValueError("Unexpected Workbench application, version, platform or channel")


def signed_bytes(data):
    fields = {k: v for k, v in data.items() if k != "signature"}
    return json.dumps(fields, sort_keys=True, separators=(",", ":"), allow_nan=False).encode()


def verify(data, key):
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey

    signer = Ed25519PublicKey.from_public_bytes(bytes.fromhex(key))
    signer.verify(bytes.fromhex(data["signature"]), signed_bytes(data))
    version = data["version"]
    version_number(version)
    if (data["application"] != NAME or data["url"] != f"{RELEASES}/tag/v{version}"
            or not isinstance(data["notes"], str) or not data["notes"].strip()
            or set(data["files"]) != set(TARGETS)):
        raise ValueError("Invalid Workbench release")
    for target, entry in data["files"].items():
        if entry["name"] != filename(target) or not HEX.fullmatch(entry["sha256"]):
            raise ValueError("Unexpected Workbench asset")
    return data


class _GitHubRedirects(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        dest = urlsplit(newurl)
        if dest.scheme != "https" or dest.netloc.lower() not in {
            "github.com", "release-assets.githubusercontent.com", "objects.githubusercontent.com",
        }:
            raise ValueError("Unexpected GitHub redirect")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def fetch(url, timeout):
    import certifi

    context = ssl.create_default_context()
    context.load_verify_locations(cafile=certifi.where())
    client = build_opener(HTTPSHandler(context=context), _GitHubRedirects())
    return client.open(Request(url, headers={"User-Agent": "Archival-Workbench-Desktop"}), timeout=timeout)


def read_manifest(key, local: Path | None = None):
    # Local signed releases support pre-publication checks with no network access.
    with (local.open("rb") if local else fetch(FEED, 5)) as stream:
        raw = stream.read(MAX_MANIFEST + 1)
    if len(raw) > MAX_MANIFEST:
        raise ValueError("Release document exceeds the allowed size")
    return verify(json.loads(raw), key)


def download(data, target, destination, progress, local=None):
    name = filename(target)
    # Freeze the tag at discovery so a second release cannot change this download.
    address = f"{RELEASES}/download/v{data['version']}/{name}"
    digest = hashlib.sha256()
    size = 0
    with (local.with_name(name).open("rb") if local else fetch(address, 45)) as src:
        with destination.open("xb") as output:
            while chunk := src.read(1024 * 1024):
                size += len(chunk)
                if size > MAX_ARCHIVE:
                    raise ValueError("Package is too large")
                digest.update(chunk)
                output.write(chunk)
                progress(size)
    if digest.hexdigest() != data["files"][target]["sha256"]:
        raise ValueError("Download did not match its signed checksum")
