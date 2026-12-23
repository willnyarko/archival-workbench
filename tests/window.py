"""Drive the real Mac/Windows webview; the harness supplies only native file-dialog selections."""

import argparse
from pathlib import Path
import sys
import tempfile
import time
import traceback

parser = argparse.ArgumentParser()
parser.add_argument("--resources", type=Path, required=True)
parser.add_argument("--input", type=Path, required=True)
args = parser.parse_args()
resources = args.resources.resolve()
sys.path.insert(0, str(resources / "application"))
from main import window, webview
from bridge import Desktop

failures = []
with tempfile.TemporaryDirectory(prefix="workbench window ") as root:
    root = Path(root)
    temp = root / "session"
    temp.mkdir()
    Desktop._dialog = lambda self, mode, **kwargs: (
        args.input.resolve() if mode == webview.FileDialog.OPEN else root
    )
    frame = window(resources, temp)

    def wait_for(js, timeout=90):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            if frame.evaluate_js(js):
                return
            time.sleep(0.15)
        raise AssertionError(
            "Window did not reach "
            + js
            + " — "
            + str(frame.evaluate_js("document.body.innerText.slice(-1200)"))
        )

    def click(js):
        frame.evaluate_js(js + ".click(); void 0")

    def drive():
        try:
            wait_for("!document.getElementById('choose').disabled")
            click("document.getElementById('choose')")
            wait_for("document.getElementById('source-info').innerText === 'Yale Custom 2.0'")
            click("document.querySelector('#operations button')")
            wait_for("document.querySelectorAll('.run .files li').length >= 5")
            assert "stopped" not in frame.evaluate_js("document.querySelector('.run h3').textContent")
            click(
                "[...document.querySelectorAll('.file-button')].find(b=>b.textContent.endsWith('-review.pdf'))"
            )
            wait_for("document.querySelector('#viewer img')?.src.startsWith('data:image/png')")
            click("document.getElementById('close')")
            click(
                "[...document.querySelectorAll('#operations button')].find(b=>b.textContent==='Make container labels')"
            )
            wait_for("document.querySelector('#options p').textContent.includes('2 boxes')")
            box_text = "document.querySelector('[name=box_folder_text]')"
            assert frame.evaluate_js(f"{box_text}.value") == "omit"
            assert frame.evaluate_js(f"Array.from({box_text}.options, o => o.value).join(',')") == "omit,range,count"
            frame.evaluate_js(f"{box_text}.value='range'; {box_text}.dispatchEvent(new Event('change')); void 0")
            click(
                "[...document.querySelectorAll('#options button')].find(b=>b.textContent==='Preview sheets')"
            )
            wait_for("document.querySelector('#viewer iframe') && document.getElementById('preview').open")
            click(
                "[...document.querySelectorAll('#pages button')].find(b=>b.textContent.startsWith('Print'))"
            )
            deadline = time.monotonic() + 10
            while len(webview.windows) < 2 and time.monotonic() < deadline:
                time.sleep(0.1)
            assert len(webview.windows) == 2
            printer = webview.windows[1]
            try:
                assert printer.evaluate_js("!!document.querySelector('.workbench-print button')")
                assert printer.evaluate_js("""
                    (() => {
                        const rows = [...document.querySelectorAll('.folder-row .label-left')];
                        return rows.length > 0 && rows.every(left => {
                            const row = left.parentElement;
                            const right = row.querySelector('.label-right');
                            const inset = getComputedStyle(left).paddingTop;
                            return left.offsetHeight === 96 && right.offsetHeight === 96 &&
                                parseFloat(inset) > 0 && inset === getComputedStyle(right).paddingTop &&
                                left.getBoundingClientRect().top === right.getBoundingClientRect().top;
                        });
                    })()
                """)
            finally:
                printer.destroy()

            click("document.getElementById('close')")
            click(
                "[...document.querySelectorAll('#options button')].find(b=>b.textContent==='Generate labels')"
            )
            wait_for("document.querySelector('.run .files')?.innerText.includes('.docx')")
            # Continue from the actual prepared EAD without a second file picker.
            click(
                "[...document.querySelectorAll('.files li')].find(li=>li.firstChild.textContent.endsWith('-aspace-ready.xml')).querySelector('.use')"
            )
            wait_for("document.getElementById('source-info').textContent === 'EAD finding aid'")
            frame.evaluate_js(
                "const r=document.getElementById('route');r.value='aspace-native';r.dispatchEvent(new Event('change')); void 0"
            )
            click(
                "[...document.querySelectorAll('#operations button')].find(b=>b.textContent==='Generate spreadsheet from EAD')"
            )
            frame.evaluate_js(
                "document.querySelector('[name=resource_uri]').value='/repositories/12/resources/3456'; void 0"
            )
            click(
                "[...document.querySelectorAll('#options button')].find(b=>b.textContent==='Create native spreadsheet')"
            )
            wait_for("document.querySelector('.run .files')?.innerText.includes('-spreadsheet.csv')")
            click("document.querySelector('.run .files .use')")
            wait_for("document.getElementById('source-info').textContent === 'ArchivesSpace native'")
            click("document.getElementById('save-all')")
            wait_for("document.getElementById('feedback').textContent.startsWith('Saved to ')")
            assert list(root.glob("Archival Workbench */*/*/*.pdf")) and list(
                root.glob("Archival Workbench */*/*.docx")
            )
            # Check the warning at both places where staff can act on it.
            nested = root / "letters.csv"
            nested.write_text(
                "collection_name,call_number,repo_code,depth,title,top_ind,child_ind\n"
                "Papers,MS 12,BRBL,1,Correspondence,97,1818\n"
                ",,,2,Letter A,97,1817\n"
                ",,,2,Letter B,97,1819\n",
                encoding="utf-8",
            )
            Desktop._dialog = lambda self, mode, **kwargs: nested
            click("document.getElementById('choose')")
            wait_for("document.getElementById('source-heading').textContent === 'letters.csv'")
            click("[...document.querySelectorAll('#operations button')].find(b=>b.textContent==='Make container labels')")
            wait_for("document.querySelector('#options p')?.textContent.includes('2 folders')")
            click("[...document.querySelectorAll('#options button')].find(b=>b.textContent==='Preview sheets')")
            wait_for("document.querySelector('#pages summary')?.innerText.includes('Note 305')")
            click("document.querySelector('#pages summary')")
            wait_for("document.querySelector('#pages li')?.innerText.includes('Box 97, Folder 1818')")
            assert "Note 305" not in frame.evaluate_js("document.querySelector('#viewer iframe').srcdoc")
            assert frame.evaluate_js("!!document.querySelector('#pages button:not(:disabled)')")
            click("document.getElementById('close')")
            click("[...document.querySelectorAll('#options button')].find(b=>b.textContent==='Generate labels')")
            wait_for("document.querySelector('.run .files')?.innerText.includes('.docx')")
            assert frame.evaluate_js("document.querySelector('.run details[open]')?.innerText.includes('Box 97, Folder 1818')")
            print("PASS parent folder guidance beside Print and generated files", flush=True)
            print(
                "PASS native file intake, import preparation, in-window PDF and label previews, Word/CSV labels, print sheet window, generated EAD to native CSV, save all",
                flush=True,
            )
        except Exception:
            failures.append(traceback.format_exc())
        finally:
            frame.destroy()

    webview.start(drive, private_mode=True)
if failures:
    sys.exit(failures[0])
