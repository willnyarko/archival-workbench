"""Exercise one signed Workbench release offline in a temporary profile.

Use --window for the native webview. The default drives the Python window bridge.
Only the simulated previous copy is instrumented. No test hook ships in a release.
"""

import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import time
import traceback

SCRIPT = Path(__file__).resolve()
OLD = "0.0.1"


def wait(read, timeout=120):
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        if result := read():
            return result
        time.sleep(.15)
    raise TimeoutError("Workbench did not reach the expected state")


def labels(api, home):
    sample = home / "example.csv"
    assert api._model.load(sample)["kind"] == "yale-custom"
    run = api.run("yale-custom", "labels", {"formats": ["word", "csv", "html", "excel"]})
    assert not run["blocked"]
    assert {Path(f).suffix for f in run["files"]} == {".docx", ".csv", ".html", ".xlsx"}


def worker(entry, home, assets, native):
    # Import the chosen build using its own isolated interpreter.
    sys.path.insert(0, str(entry.parent))
    import main
    from workbench_updates import VERSION, filename, launcher, release

    bundle = launcher.installed(entry.parent.parent)
    trial = bool(os.environ.get(launcher.READY))
    restored = bool(os.environ.get(launcher.RESTORED))
    offline = (home / "offline").exists()
    manifest = json.loads((assets / "latest.json").read_bytes())
    target = bundle.target
    base = "https://github.com/willnyarko/archival-workbench/releases"
    active = Path(os.environ[launcher.STAGE]).parent / "active"
    assert active.is_relative_to(home)
    assert not (home / "Label Generator").exists()

    def fetch(url, timeout):
        if offline:
            raise OSError("deliberately offline")
        if url == base + "/latest/download/latest.json":
            return (assets / "latest.json").open("rb")
        assert url == f"{base}/download/v{manifest['version']}/{filename(target)}"
        return (assets / filename(target)).open("rb")

    release.fetch = fetch
    if trial and not (home / "failed").exists():
        assert not active.exists()
        (home / "failed").touch()
        return 1  # A new process that exits before its window opens must never be selected.

    def exercise(api, frame=None):
        if frame:
            def click(name):
                frame.evaluate_js(f"document.getElementById('{name}').click(); void 0")

            wait(lambda: frame.evaluate_js("!!document.getElementById('app-version')?.textContent"))
        else:
            api.window_opened()

        def status():
            return api.update_status()["state"]

        if VERSION == OLD:
            if restored:
                assert status() == "idle" and not active.exists()
                (home / "restored").touch()
            else:
                wait(lambda: status() != "checking")
                assert status() == "available", api.update_status()
                if frame:
                    wait(lambda: frame.evaluate_js("!document.getElementById('update-actions').hidden"))
                    click("defer-update")
                else:
                    api.defer_update()
                wait(lambda: status() == "deferred")
            labels(api, home)
            if frame:
                wait(lambda: frame.evaluate_js("!document.getElementById('check-updates').disabled"))
                click("check-updates")
            else:
                api.check_updates()
            wait(lambda: status() == "available")
            assert api.update_status()["version"] == manifest["version"]
            if frame:
                wait(lambda: frame.evaluate_js("!document.getElementById('update-actions').hidden"))
                # Mirror the loaded fixture in the page. Cancelling must leave this session intact.
                frame.evaluate_js("accept({name: 'example.csv', kind: 'yale-custom'}); void 0")
                click("install-update")
                wait(lambda: frame.evaluate_js("document.getElementById('confirm-restart').open"))
                click("keep-working")
                assert status() == "available"
                assert frame.evaluate_js("document.getElementById('source-heading').textContent") == "example.csv"
                click("install-update")
                click("restart-confirmed")
            else:
                api.install_update()
        else:
            assert VERSION == manifest["version"] and (home / "restored").exists()
            wait(lambda: status() != "checking")
            assert status() == ("unavailable" if offline else "current"), api.update_status()
            wait(active.is_file)
            assert (active.parent / active.read_text() / "version").read_text() == VERSION
            labels(api, home)
            (home / ("reopened" if offline else "confirmed")).touch()
            if frame:
                frame.destroy()

    if native:
        start = main.webview.start
        failures = []

        def drive():
            frame = main.webview.windows[0]
            try:
                exercise(frame._js_api, frame)
            except Exception:
                failures.append(traceback.format_exc())
                frame.destroy()

        main.webview.start = lambda **kwargs: start(drive, **kwargs)
        result = main.run_window(bundle)
        if failures:
            raise AssertionError(failures[0])
        return result

    closed = threading.Event()

    class Window:
        def destroy(self):
            closed.set()

    def create(*args, **kwargs):
        window = Window()
        window.api = kwargs["js_api"]
        main.webview.windows.append(window)
        return window

    def drive(**kwargs):
        api = main.webview.windows[0].api
        exercise(api)
        if VERSION == OLD:
            wait(lambda: closed.is_set() or api.update_status()["state"] == "error", 240)
            assert closed.is_set(), api.update_status()

    main.webview.create_window = create
    main.webview.start = drive
    return main.run_window(bundle)


def verify(args, home):
    sys.path.insert(0, str(SCRIPT.parents[1]))
    from workbench_updates import VERSION, filename, release
    from workbench_updates.bundle import Bundle, extract

    assets = args.assets.resolve()
    manifest = release.read_manifest(args.public_key, assets / "latest.json")
    if manifest["version"] != VERSION:
        raise ValueError("Signed release does not match the checked out Workbench version")
    archive = assets / filename(args.target)
    with archive.open("rb") as stream:
        if hashlib.file_digest(stream, "sha256").hexdigest() != manifest["files"][args.target]["sha256"]:
            raise ValueError("Wrong package for the signed release")
    source = home / "example.csv"
    text = "collection_name,call_number,repo_code,title,top_ind,child_ind\nPapers,MS 12,BRBL,Letters,7,1-8\n"
    source.write_text(text, encoding="utf-8")
    original = Bundle(home, args.target, args.public_key).in_slot(home / "original")
    extract(archive, original)
    original.check(VERSION)
    record = original.resources / "build.json"
    info = json.loads(record.read_bytes())
    info["version"] = OLD
    record.write_text(json.dumps(info), encoding="utf-8")
    package = original.main.parent / "workbench_updates"
    init = package / "__init__.py"
    init.write_text(init.read_text(encoding="utf-8").replace(f'VERSION = "{VERSION}"', f'VERSION = "{OLD}"'),
                    encoding="utf-8")

    # Route worker commands from the test launcher through the external driver.
    with (package / "launcher.py").open("a", encoding="utf-8") as f:
        f.write(f"""
_original_command = command
def command(bundle):
    args = _original_command(bundle)
    return [*args[:-1], {str(SCRIPT)!r}, "worker", args[-1], {str(home)!r}, {str(assets)!r}, {str(int(args.window))!r}]
""")
    command = original.root / ("Archival Workbench.exe" if original.windows else "Contents/MacOS/Archival Workbench")
    env = {**os.environ, "HOME": str(home), "LOCALAPPDATA": str(home)}
    env = {k: v for k, v in env.items() if not k.startswith("ARCHIVAL_WORKBENCH_")}
    for phase in ("confirmed", "reopened"):
        with (home / "output.log").open("ab") as log:
            result = subprocess.run([str(command)], env=env, stdin=subprocess.DEVNULL, stdout=log,
                                    stderr=subprocess.STDOUT, timeout=720)
        if result.returncode or not (home / phase).exists():
            raise RuntimeError((phase, result.returncode, (home / "output.log").read_text(errors="replace")[-1500:],
                                [p.read_text(errors="replace")[-1500:] for p in home.glob("error*.txt")]))
        (home / "offline").touch(exist_ok=True)
    assert source.read_text(encoding="utf-8") == text
    assert (home / "failed").exists() and (home / "restored").exists()
    print("PASS", args.target, "native window" if args.window else "bridge",
          "defer, rollback, retry, activation, offline relaunch, local labels and source preservation")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Run the test with assertions enabled")
    if sys.argv[1:2] == ["worker"]:
        root = Path(sys.argv[3])
        try:
            raise SystemExit(worker(Path(sys.argv[2]), root, Path(sys.argv[4]), bool(int(sys.argv[5]))))
        except Exception:
            (root / f"error-{os.getpid()}.txt").write_text(traceback.format_exc(), encoding="utf-8")
            raise
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--assets", required=True, type=Path)
    parser.add_argument("--target", required=True)
    parser.add_argument("--public-key", required=True)
    parser.add_argument("--window", action="store_true")
    with tempfile.TemporaryDirectory(prefix="aw-") as tmp:
        verify(parser.parse_args(), Path(tmp).resolve())
