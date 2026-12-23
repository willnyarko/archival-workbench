"""Keep the installed launcher usable while a new desktop version proves it can open."""

from __future__ import annotations

from contextlib import ExitStack, contextmanager, suppress
import errno
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import threading
import time
import uuid

from . import NAME, VERSION, release
from .bundle import Bundle


# These values are shared by the installed launcher and subsequent desktop releases.
RESTART = 73
STAGE = "ARCHIVAL_WORKBENCH_UPDATE_STAGE"
READY = "ARCHIVAL_WORKBENCH_UPDATE_READY"
RESTORED = "ARCHIVAL_WORKBENCH_UPDATE_RESTORED"
SUPERVISED = "ARCHIVAL_WORKBENCH_SUPERVISED"
OPEN_TIMEOUT = 90
# Keep the nested Python and XML resources within ordinary Windows path limits.
_SLOT = re.compile(r"build-[0-9a-f]{16}")


def storage(install: Bundle) -> Path:
    if sys.platform == "win32":
        parent = Path(os.environ.get("LOCALAPPDATA") or Path.home() / "AppData/Local")
    else:
        parent = Path.home() / "Library/Application Support"
    identity = (os.path.normcase(str(install.root.resolve())) + "|" + install.target + "|" + install.key).encode()
    return parent / NAME / "updates" / hashlib.sha256(identity).hexdigest()[:16]


@contextmanager
def try_lock(path: Path):
    """A process-scoped lock. The OS releases it even on abrupt termination."""
    with path.open("a+b") as handle:
        try:
            if os.name == "nt":
                import msvcrt
                handle.seek(0)
                msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                import fcntl
                fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError as exc:
            if exc.errno not in (errno.EACCES, errno.EAGAIN, errno.EDEADLK):
                raise
            yield False
        else:
            yield True


def read_slot(path: Path) -> str:
    try:
        name = path.read_text(encoding="ascii").strip()
    except (FileNotFoundError, UnicodeError):
        return ""
    return name if _SLOT.fullmatch(name) else ""


def write_marker(path: Path, value: str) -> None:
    temporary = path.with_suffix(".tmp")
    with temporary.open("w", encoding="utf-8") as stream:
        stream.write(value)
        stream.flush()
        os.fsync(stream.fileno())
    os.replace(temporary, path)
    if os.name == "posix":
        # Preserve the rename across a power loss on filesystems supporting directory fsync.
        try:
            directory = os.open(path.parent, os.O_RDONLY)
            try:
                os.fsync(directory)
            finally:
                os.close(directory)
        except OSError:
            pass


def collect(store: Path, retained: set[str], own_session: Path) -> None:
    # Other open instances may still need an earlier version's files.
    for lease in store.glob("session-*.lock"):
        if lease != own_session:
            with try_lock(lease) as unused:
                if not unused:
                    return
            with suppress(OSError):
                lease.unlink(missing_ok=True)
    for slot in store.glob("build-*"):
        if slot.name not in retained and _SLOT.fullmatch(slot.name):
            shutil.rmtree(slot, ignore_errors=True)


def command(bundle):
    interpreter = bundle.python
    if bundle.windows and Path(sys.executable).name.lower() == "pythonw.exe":
        interpreter = interpreter.with_name("pythonw.exe")
    return [str(interpreter), "-I", "-B", str(bundle.main)]


def launch(bundle, args, env):
    return subprocess.Popen([*command(bundle), *args], env=env, stdin=subprocess.PIPE)


def watch_launcher() -> None:
    """Close an orphaned UI if the owning launcher disappears during an update."""
    if os.environ.get(SUPERVISED) and sys.stdin is not None:
        def watch():
            os.read(sys.stdin.fileno(), 1)  # EOF when the launcher exits, including forced exits
            os._exit(1)
        threading.Thread(target=watch, name="desktop-launcher-watch", daemon=True).start()


def opened(process: subprocess.Popen, marker: Path, version: str, timeout: float) -> bool:
    deadline = time.monotonic() + timeout
    while process.poll() is None and time.monotonic() < deadline:
        if marker.exists():
            return marker.read_text(encoding="utf-8") == version and process.poll() is None
        time.sleep(0.1)
    return False


def stop(process: subprocess.Popen) -> None:
    if process.poll() is None:
        process.terminate()
        try:
            process.wait(timeout=5)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()


def try_version(base: Bundle, store: Path, stage: Path, active: str, args: list[str],
                env: dict, timeout: float) -> subprocess.Popen | None:
    """The active pointer is the commit. Every failure before it leaves the old copy in place."""
    process = None
    try:
        candidate = base.in_slot(stage)
        version = (stage / "version").read_text(encoding="utf-8")
        if release.version_number(version) <= release.version_number(active_version(store, active)):
            raise ValueError("The staged version must be newer")
        candidate.check(version)
        write_marker(store / "trial", stage.name)
        process = launch(candidate, args, {**env, READY: str(stage / "ready")})
        if not opened(process, stage / "ready", version, timeout):
            raise ValueError("Updated interface did not open")
        write_marker(store / "previous", active)
        write_marker(store / "active", stage.name)
        return process
    except (OSError, ValueError, KeyError, TypeError):
        if process is not None:
            stop(process)
            process.stdin.close()
        shutil.rmtree(stage, ignore_errors=True)
        return None


def active_version(store, slot):
    return (store / slot / "version").read_text(encoding="ascii") if slot else VERSION


def run_versions(base: Bundle, store: Path, args: list[str], writer: bool, active: str,
                 *, timeout: float = OPEN_TIMEOUT) -> int:
    trial = None
    interrupted = read_slot(store / "trial") if writer else ""
    restored = bool(interrupted and interrupted != active)
    while True:
        stage = store / ("build-" + uuid.uuid4().hex[:16])
        env = os.environ.copy()
        for key in (STAGE, READY, RESTORED):
            env.pop(key, None)
        env[SUPERVISED] = "1"
        if writer:
            env[STAGE] = str(stage)
        if trial:
            process = try_version(base, store, trial, active, args, env, timeout)
            if process is None:
                restored = True
                trial = None
                continue
            active = trial.name
        else:
            if restored:
                env[RESTORED] = "1"
            current = base.in_slot(store / active) if active else base
            try:
                if active:
                    version = active_version(store, active)
                    if release.version_number(version) <= release.version_number(VERSION):
                        raise ValueError("A newer version is already installed")
                    current.check(version)
                process = launch(current, args, env)
            except (OSError, ValueError, TypeError, KeyError):
                if not active:
                    raise
                previous = read_slot(store / "previous")
                active = previous if previous != active else ""
                if writer:
                    write_marker(store / "active", active)
                restored = True
                continue
        if writer:
            with suppress(OSError):
                (store / "trial").unlink(missing_ok=True)
        try:
            result = process.wait()
        finally:
            process.stdin.close()
        if not writer or result != RESTART or not (stage / "version").is_file():
            return result
        restored = False
        trial = stage


def supervise(base: Bundle, store: Path, args: list[str], *, timeout: float = OPEN_TIMEOUT) -> int:
    session = store / ("session-" + uuid.uuid4().hex + ".lock")
    with ExitStack() as locks:
        try:
            store.mkdir(mode=0o700, parents=True, exist_ok=True)
            registered = locks.enter_context(try_lock(session))
            writer = registered and locks.enter_context(try_lock(store / "manager.lock"))
        except OSError:
            writer = False  # A read-only profile can still open its working version.
        try:
            active = read_slot(store / "active")
        except PermissionError:
            active = ""
        try:
            if writer:
                with suppress(OSError):
                    collect(store, {active, read_slot(store / "previous")}, session)
            return run_versions(base, store, args, writer, active, timeout=timeout)
        finally:
            locks.close()
            with suppress(OSError):
                session.unlink(missing_ok=True)


def installed(resources):
    """Source runs and unsigned local builds never contact an update service."""
    path = resources / "build.json"
    if not path.is_file():
        return None
    record = json.loads(path.read_bytes())
    if not record.get("update"):
        return None
    target = record["target"]
    key = record["update"]["public_key"]
    release.validate_build(record, target, VERSION, key)
    root = resources.parent if target == "windows-x64" else resources.parents[1]
    return Bundle(root, target, key)


def confirm_open():
    """Only a working UI bridge can acknowledge this particular trial."""
    if os.environ.get(SUPERVISED) and (marker := os.environ.get(READY)):
        write_marker(Path(marker), VERSION)
