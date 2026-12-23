"""Only files selected by the user, or produced by this session, cross the window boundary."""

from __future__ import annotations

import base64
import csv
from dataclasses import dataclass
import io
import itertools
from pathlib import Path
import shutil
import tempfile
from threading import RLock
import uuid

from lxml import etree, html
import pypdfium2 as pdfium
import webview

from workflow import NATIVE, YALE, Workbench, Result
from label_generator.cli_core.repositories import repositories

TEMPLATES = {
    "yale": (YALE, "yale-custom-template.csv"),
    "columns": (YALE, "available-columns.csv"),
    "native": (NATIVE, "native-importer-template.csv"),
    "workbook": (NATIVE, "native-importer-template.xlsx"),
}


@dataclass
class Run:
    source: str
    route: str
    action: str
    result: Result


class Desktop:
    def __init__(self, resources, scratch, updates=None):
        self._updates = updates
        self._model = Workbench(resources, scratch)
        self._runs = {}
        self._lock = RLock()

    def window_opened(self):
        return self._updates.opened() if self._updates else None

    def update_status(self):
        return self._updates.status() if self._updates else None

    def check_updates(self):
        return self._updates.check() if self._updates else None

    def defer_update(self):
        return self._updates.defer() if self._updates else None

    def install_update(self):
        if not self._updates:
            return None
        with self._lock:
            if len(webview.windows) > 1:
                raise ValueError("Close the print window before restarting Archival Workbench.")
            return self._updates.install()

    def _dialog(self, mode, **kwargs):
        selection = webview.windows[0].create_file_dialog(mode, **kwargs)
        if not selection:
            return None
        return Path(selection if isinstance(selection, str) else selection[0])

    def choose_source(self):
        selected = self._dialog(
            webview.FileDialog.OPEN,
            file_types=("Archival sources (*.csv;*.xlsx;*.xml;*.ead)", "All files (*.*)"),
        )
        if selected:
            with self._lock:
                return self._model.load(selected)

    def save_template(self, key):
        route, name = TEMPLATES[key]
        chosen = self._dialog(webview.FileDialog.SAVE, save_filename=name)
        if chosen:
            src = self._model.resources / "routes" / route / "templates" / name
            # A successful native Save dialog authorizes replacing that one destination.
            with tempfile.NamedTemporaryFile(dir=chosen.parent, delete=False) as tmp:
                stage = Path(tmp.name)
            try:
                shutil.copyfile(src, stage)
                stage.replace(chosen)
            finally:
                stage.unlink(missing_ok=True)
            return str(chosen)

    def repository_choices(self):
        return [[r.code, r.display] for r in repositories()]

    def print_labels(self, token, index):
        with self._lock:
            path = self._file(token, index)
            if self._runs[token].action != "labels" or path.suffix != ".html":
                raise ValueError("Choose a generated HTML label sheet to print.")
            # The print window contains precisely the generated stock layout. Its controls disappear on paper.
            sheet = self.preview(token, index)["content"]
            doc = html.document_fromstring(sheet)
            style = etree.SubElement(doc.find("head"), "style")
            style.text = "@media print { .workbench-print {display:none!important} }"
            toolbar = etree.Element(
                "div", {"class": "workbench-print", "style": "padding:12px;font:16px system-ui"}
            )
            control = etree.SubElement(toolbar, "button", onclick="window.print()")
            control.text = "Print sheets…"
            control.tail = "  Use the specified label stock and print at 100% scale."
            doc.find("body").insert(0, toolbar)
            webview.create_window(
                "Print container labels",
                html=etree.tostring(doc, method="html", encoding="unicode"),
                width=900,
                height=760,
            )
            return True

    def collection_identity(self):
        with self._lock:
            return self._model.collection_identity()

    def label_info(self, options):
        with self._lock:
            return self._model.label_info(options)

    def run(self, route, action, options):
        with self._lock:
            result = self._model.run(route, action, options)
            token = uuid.uuid4().hex
            source = self._model.source.original.name
            self._runs[token] = Run(source, route, action, result)
            return {
                "token": token,
                "source": source,
                "blocked": result.blocked,
                "notes": result.notes,
                "files": [p.relative_to(result.folder).as_posix() for p in result.files],
            }

    def _file(self, token, index):
        result = self._runs[token].result
        if type(index) != int or not 0 <= index < len(result.files):
            raise ValueError("Select a file from these results.")
        return result.files[index]

    def use_output(self, token, index):
        with self._lock:
            return self._model.load(self._file(token, index))

    def preview(self, token, index, page=0):
        with self._lock:
            path = self._file(token, index)
            ext = path.suffix.lower()
            if ext == ".pdf":
                with pdfium.PdfDocument(path) as doc:
                    if not 0 <= page < len(doc):
                        raise ValueError("Choose a page in this PDF.")
                    image = doc[page].render(scale=1.4).to_pil()
                    stream = io.BytesIO()
                    image.save(stream, format="PNG")
                    return {
                        "kind": "pdf",
                        "pages": len(doc),
                        "page": page,
                        "image": "data:image/png;base64," + base64.b64encode(stream.getvalue()).decode(),
                    }
            if ext == ".html":
                doc = html.parse(str(path))
                for element in doc.xpath("//script|//iframe|//object|//embed|//base|//link"):
                    element.getparent().remove(element)
                for element in doc.iter():
                    for key in list(element.attrib):
                        if key.lower().startswith("on") or key.lower() in {"src", "href", "action", "srcset"}:
                            element.attrib.pop(key)
                return {"kind": "html", "content": etree.tostring(doc, method="html", encoding="unicode")}
            if ext == ".csv":
                with path.open(encoding="utf-8-sig", errors="replace", newline="") as stream:
                    rows = list(itertools.islice(csv.reader(stream), 101))
                return {"kind": "csv", "rows": rows[:100], "more": len(rows) > 100}
            if ext in {".txt", ".xml", ".ead"}:
                with path.open(encoding="utf-8-sig", errors="replace") as stream:
                    text = stream.read(131073)
                return {"kind": "text", "content": text[:131072], "more": len(text) > 131072}
            return {"kind": "office"}

    def save(self, tokens):
        with self._lock:
            if not tokens:
                raise ValueError("Run an action before saving.")
            parent = self._dialog(webview.FileDialog.FOLDER)
            if not parent:
                return None
            name = "Archival Workbench " + uuid.uuid4().hex[:10]
            destination = parent / name
            with tempfile.TemporaryDirectory(dir=parent, prefix=".workbench-") as stage:
                payload = Path(stage) / name
                payload.mkdir()
                for n, token in enumerate(dict.fromkeys(tokens), 1):
                    run = self._runs[token]
                    label = f"{n:02d} {run.source} {run.action}"
                    saved = payload / label
                    shutil.copytree(run.result.folder, saved)
                    summary = [
                        f"Source: {run.source}",
                        f"Action: {run.action}",
                        f"Route: {run.route}",
                        "Stopped" if run.result.blocked else "Completed",
                        "",
                        *run.result.notes,
                    ]
                    (saved / "Workbench result.txt").write_text("\n".join(summary) + "\n", encoding="utf-8")
                payload.rename(destination)
            return str(destination)
