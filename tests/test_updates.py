"""Offline invariants of the Workbench release, window and launcher."""

import hashlib
import io
import json
import os
import stat
from threading import Event
import time
from zipfile import ZipFile, ZipInfo

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
import pytest

import release_desktop
from workbench_updates import FEED, NAME, RELEASES, TARGETS, VERSION, filename, launcher, release
from workbench_updates.bundle import Bundle, extract
from workbench_updates.channel import Channel

NEXT = "9.10.0"
REPO = "https://github.com/willnyarko/archival-workbench/releases"


@pytest.fixture
def key():
    return Ed25519PrivateKey.generate()


def public(key):
    return key.public_key().public_bytes_raw().hex()


def manifest(key, version=NEXT, **changes):
    data = dict(application=NAME, version=version, notes="Local release",
                url=f"{REPO}/tag/v{version}", files={
                    target: dict(name=filename(target), sha256=hashlib.sha256(target.encode()).hexdigest())
                    for target in TARGETS})
    data.update(changes)
    data["signature"] = key.sign(release.signed_bytes(data)).hex()
    return data


def settled(channel):
    end = time.monotonic() + 5
    while time.monotonic() < end:
        status = channel.status()
        if status["state"] not in {"checking", "downloading", "verifying"}:
            return status["state"]
        time.sleep(0.01)
    pytest.fail("Channel did not settle")


@pytest.fixture
def app(tmp_path, monkeypatch, key):
    for name in (launcher.RESTORED, launcher.READY, launcher.SUPERVISED):
        monkeypatch.delenv(name, raising=False)
    monkeypatch.setenv(launcher.STAGE, str(tmp_path / "build-stage"))
    return Bundle(tmp_path / NAME, "windows-x64", public(key))


@pytest.mark.parametrize("target", ["windows-x64", "mac-arm64", "mac-x64"])
def test_check_and_download_use_only_versioned_workbench_assets(tmp_path, key, monkeypatch, target):
    assert FEED == REPO + "/latest/download/latest.json" and RELEASES == REPO
    name = f"Archival-Workbench-{target}.zip"
    requests = []

    def fetch(url, timeout):
        requests.append(url)
        return io.BytesIO(json.dumps(manifest(key)).encode() if url == FEED else target.encode())

    monkeypatch.setattr(release, "fetch", fetch)
    offer = release.read_manifest(public(key))
    progress = []
    release.download(offer, target, tmp_path / name, progress.append)
    assert requests == [FEED, f"{REPO}/download/v{NEXT}/{name}"]
    assert progress == [len(target)] and (tmp_path / name).read_bytes() == target.encode()


def test_signed_data_rejects_changed_notes_or_key(key):
    data = manifest(key)
    with pytest.raises(InvalidSignature):
        release.verify(data, public(Ed25519PrivateKey.generate()))
    data["notes"] += " (edited)"
    with pytest.raises(InvalidSignature):
        release.verify(data, public(key))


@pytest.mark.parametrize("changes", [
    {"application": "Label Generator"}, {"url": "https://github.com/willnyarko/label-generator/releases"},
    {"version": "1.3.0-beta"}, {"notes": ""}, {"files": {}},
])
def test_even_signed_manifest_must_describe_this_stable_release(key, changes):
    with pytest.raises(ValueError):
        release.verify(manifest(key, **changes), public(key))


def test_cannot_substitute_another_platform(key):
    files = manifest(key)["files"]
    files["mac-arm64"] = files["mac-x64"]
    with pytest.raises(ValueError):
        release.verify(manifest(key, files=files), public(key))


@pytest.mark.parametrize("url", ["http://github.com/example", "https://github.com.invalid/zip",
                                 "https://github.com@invalid.test/test"])
def test_redirect_guard(url):
    with pytest.raises(ValueError):
        release._GitHubRedirects().redirect_request(None, None, 302, "", {}, url)


def test_manual_retry_and_defer_never_install(app, monkeypatch, key):
    assert release.version_number("1.10.0") > release.version_number("1.9.8")
    ready = Event()
    calls = []

    def discover(*args):
        calls.append(args)
        assert ready.wait(3)
        return manifest(key)

    monkeypatch.setattr(release, "read_manifest", discover)
    channel = Channel(app, lambda: pytest.fail("unexpected restart"))
    assert channel.opened()["state"] == channel.check()["state"] == "checking"
    ready.set()
    assert settled(channel) == "available" and len(calls) == 1
    assert channel.status()["notes"] == "Local release"
    assert channel.defer()["state"] == channel.install()["state"] == "deferred"
    channel.check()
    assert settled(channel) == "available" and len(calls) == 2
    assert not channel.stage.exists()


@pytest.mark.parametrize("version", [VERSION, "0.0.1"])
def test_no_downgrades(app, monkeypatch, key, version):
    monkeypatch.setattr(release, "read_manifest", lambda *args: manifest(key, version))
    channel = Channel(app, None)
    channel.opened()
    assert settled(channel) == "current"
    assert channel.install()["state"] == "current"


def test_disabled_unkeyed_and_second_instance_are_local_only(app, monkeypatch):
    monkeypatch.setattr(release, "fetch", lambda *args: pytest.fail("Unexpected network call"))
    assert Channel(None, None).opened()["state"] == "disabled"
    assert Channel(app, None, disabled=True).check()["state"] == "disabled"
    monkeypatch.delenv(launcher.STAGE)
    assert Channel(app, None).opened()["state"] == "disabled"


def test_retry_after_offline_and_bad_archive_preserves_session(app, monkeypatch, key, tmp_path):
    calls = []
    path = tmp_path / "latest.json"
    channel = Channel(app, lambda: calls.append("restart"), local=path)
    channel.opened()
    assert settled(channel) == "unavailable"
    path.write_text(json.dumps(manifest(key)))
    path.with_name(filename(app.target)).write_bytes(b"wrong checksum")
    channel.check()
    assert settled(channel) == "available"
    channel.install()
    assert settled(channel) == "error"
    assert not calls and not channel.stage.exists()
    assert channel.defer()["state"] == "deferred"


@pytest.mark.parametrize("change", ["application", "target", "version", "key", "channel"])
def test_staged_bundle_identity_must_match(app, change):
    data = dict(application=NAME, version=NEXT, target=app.target, update=release.settings(app.key))
    if change == "key":
        data["update"]["public_key"] = "0" * 64
    elif change == "channel":
        data["update"]["url"] = "https://example.org/feed"
    else:
        data[change] = "other"
    with pytest.raises(ValueError):
        release.validate_build(data, app.target, NEXT, app.key)


@pytest.mark.parametrize("member", ["../escape", "/absolute", "drive:stream", "dir\\file", "a.", "A", "link"])
def test_reject_unsafe_archive_members(tmp_path, app, member):
    archive = tmp_path / "download.zip"
    with ZipFile(archive, "w") as z:
        z.writestr(NAME + "/a", "one")
        raw_name = NAME + "/" + member
        info = ZipInfo(raw_name)
        # ZipInfo normalizes backslashes on Windows before the writer sees them.
        info.filename = raw_name
        if member == "link":
            info.external_attr = (stat.S_IFLNK | 0o777) << 16
        z.writestr(info, "two")
    with ZipFile(archive) as z:
        assert z.infolist()[-1].orig_filename == raw_name
    with pytest.raises(ValueError):
        extract(archive, app)
    assert not (tmp_path / "escape").exists()


def test_lock_and_storage_isolation(app, monkeypatch, tmp_path):
    monkeypatch.setenv("LOCALAPPDATA", str(tmp_path))
    monkeypatch.setenv("HOME", str(tmp_path))
    slot = launcher.storage(app)
    assert slot.parent.name == "updates" and slot.parent.parent.name == NAME
    assert slot != launcher.storage(Bundle(app.root, app.target, "a" * 64))
    assert slot != launcher.storage(Bundle(app.root, "mac-arm64", app.key))
    assert slot != launcher.storage(app.in_slot(tmp_path / "second"))
    lock = tmp_path / "manager.lock"
    with launcher.try_lock(lock) as first, launcher.try_lock(lock) as second:
        assert first and not second
    with launcher.try_lock(lock) as third:
        assert third


def test_hung_trial_cannot_become_active(tmp_path, app, monkeypatch):
    import sys

    slot = tmp_path / ("build-" + "a" * 16)
    slot.mkdir()
    launcher.write_marker(tmp_path / "trial", slot.name)
    assert launcher.read_slot(tmp_path / "trial") == slot.name
    launcher.write_marker(slot / "version", NEXT)
    monkeypatch.setattr(Bundle, "check", lambda *args: None)
    monkeypatch.setattr(launcher, "command", lambda *args: [sys.executable, "-c", "import time;time.sleep(30)"])
    assert launcher.try_version(app, tmp_path, slot, "", [], os.environ.copy(), 0.05) is None
    assert not (tmp_path / "active").exists() and not slot.exists()


def test_incomplete_or_wrong_tag_cannot_produce_release(tmp_path, key):
    out = tmp_path / "assets"
    with pytest.raises(ValueError):
        release_desktop.prepare(tmp_path, out, "v0.0.0", "Notes", key)
    with pytest.raises(FileNotFoundError):
        release_desktop.prepare(tmp_path, out, "v" + VERSION, "Notes", key)
    assert not out.exists()


def test_hash_failure_precedes_extraction(app, monkeypatch, key, tmp_path):
    monkeypatch.setattr(release, "fetch", lambda *args: io.BytesIO(b"wrong archive"))
    with pytest.raises(ValueError, match="signed checksum"):
        release.download(manifest(key), app.target, tmp_path / "asset.zip", lambda _: None)


def test_unkeyed_build_keeps_its_original_launcher(app):
    assert launcher.installed(app.resources) is None
    app.resources.mkdir(parents=True)
    record = app.resources / "build.json"
    record.write_text(json.dumps({"update": None}))
    assert launcher.installed(app.resources) is None
    record.write_text(json.dumps(dict(application=NAME, target=app.target, version=VERSION,
                                      update=release.settings(app.key))))
    assert launcher.installed(app.resources) == app


def test_interrupted_update_reopens_last_confirmed_build(app, tmp_path, monkeypatch):
    previous = "build-" + "1" * 16
    good = "build-" + "2" * 16
    trial = "build-" + "3" * 16
    for name in (previous, good, trial):
        (tmp_path / name).mkdir()
    for name, value in (("active", good), ("previous", previous), ("trial", trial)):
        launcher.write_marker(tmp_path / name, value)
    launcher.write_marker(tmp_path / good / "version", NEXT)
    launched = []

    class Open:
        stdin = io.BytesIO()

        def wait(self):
            return 0

    def launch(bundle, args, env):
        launched.append((bundle, env.get(launcher.RESTORED)))
        return Open()

    monkeypatch.setattr(launcher, "launch", launch)
    monkeypatch.setattr(Bundle, "check", lambda *args: None)
    assert launcher.supervise(app, tmp_path, []) == 0
    assert launched == [(app.in_slot(tmp_path / good), "1")]
    assert (tmp_path / previous).exists()
    assert not (tmp_path / trial).exists() and not (tmp_path / "trial").exists()
    assert launcher.read_slot(tmp_path / "active") == good


def test_second_window_does_not_collect_files_in_use(app, tmp_path):
    other = tmp_path / "session-other.lock"
    old = tmp_path / ("build-" + "f" * 16)
    old.mkdir()
    with launcher.try_lock(other) as held:
        assert held
        launcher.collect(tmp_path, set(), tmp_path / "session-current.lock")
        assert old.exists()
    launcher.collect(tmp_path, set(), tmp_path / "session-current.lock")
    assert not old.exists()
