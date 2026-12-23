"""Background discovery and user-initiated installation for one Workbench window."""

from __future__ import annotations

import os
from pathlib import Path
import shutil
from threading import RLock, Thread

from . import VERSION, launcher, release
from .bundle import extract, probe


class Channel:
    def __init__(self, bundle, restart, *, local=None, disabled=False):
        self.bundle = bundle
        self.local = local
        self.restart = restart
        slot = os.environ.get(launcher.STAGE)
        self.stage = Path(slot) if slot and bundle and not disabled else None
        self.restored = bool(os.environ.get(launcher.RESTORED))
        self._state = "idle" if self.stage else "disabled"
        self._offer = None
        self._mb = 0
        self._lock = RLock()

    def status(self):
        with self._lock:
            result = dict(state=self._state, current=VERSION, restored=self.restored)
            if self._offer:
                result.update(version=self._offer["version"], notes=self._offer["notes"], mb=self._mb)
            return result

    def opened(self):
        launcher.confirm_open()
        if not self.restored and self.status()["state"] == "idle":
            return self.check()
        return self.status()

    def check(self):
        with self._lock:
            if self._state in ("idle", "unavailable", "current", "available", "error", "deferred"):
                self._offer = None
                self._state = "checking"
                Thread(target=self._discover, daemon=True, name="workbench-check").start()
            return self.status()

    def _discover(self):
        try:
            data = release.read_manifest(self.bundle.key, self.local)
            newer = release.version_number(data["version"]) > release.version_number(VERSION)
            with self._lock:
                self._offer = data if newer else None
                self._state = "available" if newer else "current"
        except Exception:
            # Connectivity and invalid metadata must never prevent local processing.
            with self._lock:
                self._state = "unavailable"

    def defer(self):
        with self._lock:
            if self._state in ("available", "error"):
                self._offer = None
                self._state = "deferred"
            return self.status()

    def install(self):
        with self._lock:
            if self._state in ("available", "error"):
                self._state, self._mb = "downloading", 0
                Thread(target=self._stage, daemon=True, name="workbench-install").start()
            return self.status()

    def _progress(self, size):
        with self._lock:
            self._mb = size // (1024 * 1024)

    def _stage(self):
        created = False
        try:
            self.stage.mkdir(mode=0o700)
            created = True
            archive = self.stage / "download.zip"
            release.download(self._offer, self.bundle.target, archive, self._progress, self.local)
            with self._lock:
                self._state = "verifying"
            candidate = self.bundle.in_slot(self.stage)
            extract(archive, candidate)
            archive.unlink()
            version = self._offer["version"]
            probe(candidate, version)
            launcher.write_marker(self.stage / "version", version)
            with self._lock:
                self._state = "restarting"
            self.restart()
        except Exception:
            # Keep the current session and its files available, including on a disk error.
            if created:
                shutil.rmtree(self.stage, ignore_errors=True)
            with self._lock:
                self._state = "error"
