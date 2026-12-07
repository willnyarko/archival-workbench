from pathlib import Path
import sys
import tempfile

# The bundled interpreter runs in isolated mode; only this application owns its modules.
APP = Path(__file__).resolve().parent
sys.path.insert(0, str(APP))

import webview
from bridge import Desktop


def window(resources, scratch):
    page = (APP / "index.html").read_text(encoding="utf-8")
    page = page.replace("/*WORKBENCH_STYLE*/", (APP / "style.css").read_text(encoding="utf-8"))
    page = page.replace("/*WORKBENCH_SCRIPT*/", (APP / "ui.js").read_text(encoding="utf-8"))
    return webview.create_window(
        "Archival Workbench",
        html=page,
        js_api=Desktop(resources, scratch),
        width=1180,
        height=820,
        min_size=(720, 550),
        maximized=sys.platform == "win32",
        background_color="#f8f8f5",
    )


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="archival-workbench-") as temp:
        window(APP.parent, Path(temp))
        webview.start(private_mode=True)
