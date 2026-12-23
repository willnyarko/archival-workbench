from pathlib import Path
import os
import sys
import tempfile

# The bundled interpreter runs in isolated mode; only this application owns its modules.
APP = Path(__file__).resolve().parent
sys.path.insert(0, str(APP))

from workbench_updates import VERSION, launcher
from workbench_updates.channel import Channel

# Keep the long-lived launcher independent of the native toolkit and workflow.
if __name__ == "__main__":
    if "--version" in sys.argv:
        if sys.stdout:
            print(VERSION)
        raise SystemExit(0)
    installation = launcher.installed(APP.parent)
    if installation and not os.environ.get(launcher.SUPERVISED):
        raise SystemExit(launcher.supervise(installation, launcher.storage(installation), sys.argv[1:]))

import webview
from bridge import Desktop


def window(resources, scratch, updates=None):
    page = (APP / "index.html").read_text(encoding="utf-8")
    page = page.replace("/*WORKBENCH_STYLE*/", (APP / "style.css").read_text(encoding="utf-8"))
    page = page.replace("/*WORKBENCH_SCRIPT*/", (APP / "ui.js").read_text(encoding="utf-8"))
    return webview.create_window(
        "Archival Workbench",
        html=page,
        js_api=Desktop(resources, scratch, updates),
        width=1180,
        height=820,
        min_size=(720, 550),
        maximized=sys.platform == "win32",
        background_color="#f8f8f5",
    )


def run_window(bundle):
    launcher.watch_launcher()
    restart = False

    def reopen():
        nonlocal restart
        restart = True
        frame.destroy()

    updates = Channel(bundle, reopen, disabled="--no-update-check" in sys.argv)
    with tempfile.TemporaryDirectory(prefix="archival-workbench-") as temp:
        frame = window(APP.parent, Path(temp), updates)
        webview.start(private_mode=True)
    return launcher.RESTART if restart else 0


if __name__ == "__main__":
    raise SystemExit(run_window(installation))
