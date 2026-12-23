"""Full-size box labels keep their spacing with and without folder details."""

from label_generator.cli_core.models.lrr import BoxLRR, LrrBundle
from label_generator.projections.html import render_box_html
from label_generator.projections.options import RenderOptions
from label_generator.projections.word import render_box_docx


def test_standard_box_layout_and_optional_range():
    row = BoxLRR("Example Archives", "Example papers", "MS 12", "2", "3 folders",
                 "1", "3", all_series=["Series II. Photographs"])
    document = render_box_docx([row])
    table = document.tables[0]
    assert [col.width.twips for col in table.columns] == [5760, 270, 5760]
    assert [r.height.twips for r in table.rows] == [4800] * 3
    section = document.sections[0]
    assert (section.top_margin.twips, section.left_margin.twips) == (720, 225)
    lines = table.cell(0, 0).paragraphs
    assert [p.text for p in lines] == ["Example Archives", "Example papers", "MS 12",
                                      "Series II. Photographs", "Box 2"]
    assert all((p.runs[0].font.name, p.runs[0].font.size.pt) == ("Arial", 10) for p in lines)
    assert all(p.paragraph_format.line_spacing.pt == 11.5 for p in lines)
    assert [p.paragraph_format.space_after.pt for p in lines] == [34.5, 11.5, 11.5, 34.5, 0]
    shown = render_box_docx([row], box_folder_text="show").tables[0].cell(0, 0).paragraphs
    assert [p.text for p in shown[:-1]] == [p.text for p in lines]
    assert shown[-1].text == "Folders 1–3"
    bundle = LrrBundle(folders=[], boxes=[row])
    proof = render_box_html(bundle)
    assert "Folders 1–3" not in proof and "padding-top:34.5pt" in proof
    assert "Folders 1–3" in render_box_html(bundle, options=RenderOptions(box_folder_text="show"))


def test_no_series_keeps_the_box_distinct():
    row = BoxLRR("Example Archives", "Example papers", "MS 12", "1", None)
    lines = render_box_docx([row]).tables[0].cell(0, 0).paragraphs
    assert [p.text for p in lines[-2:]] == ["MS 12", "Box 1"]
    assert lines[-2].paragraph_format.space_after.pt == 46


def test_workbench_box_options_keep_folder_labels_and_row_numbers(tmp_path):
    import csv
    from zipfile import ZipFile

    from openpyxl import load_workbook
    from workflow import Workbench, YALE

    workbench = Workbench(tmp_path, tmp_path)
    source = tmp_path / "example.csv"
    for second in ("1", "9"):
        source.write_text("collection_name,call_number,repo_code,title,top_ind,child_ind\n"
                          "Papers,MS 12,BRBL,Letters,7,1-8\n"
                          f"Papers,MS 12,BRBL,Photos,8,{second}\n")
        workbench.load(source)
        baseline = None
        for mode in (None, "range", "count", "omit"):
            options = {"formats": ["html", "word", "csv", "excel"]}
            if mode:
                options["box_folder_text"] = mode
            result = workbench.run(YALE, "labels", options)

            def path(suffix):
                return next(p for p in result.files if p.name.endswith(suffix))

            with ZipFile(path("_box_labels.docx")) as doc:
                word = doc.read("word/document.xml").decode()
            for view in (word, path("_box_labels.html").read_text()):
                assert ("Folders 1–8" in view) == (mode == "range")
                assert (f"Folder {second}<" in view) == (mode == "range")
                assert ("8 folders" in view) == ("1 folder" in view) == (mode == "count")
            with path("_box_rows.csv").open(encoding="utf-8-sig") as file:
                row = next(csv.DictReader(file))
            assert row["FOLDER_COUNT"] == ("8 folders" if mode == "count" else "")
            assert row["FIRST_FOLDER"] == ("1" if mode == "range" else "")
            assert row["LAST_FOLDER"] == ("8" if mode == "range" else "")
            book = load_workbook(path("_box.xlsx"), read_only=True)
            headers, values, _ = list(book.active.values)
            book.close()
            assert {k: v or "" for k, v in zip(headers, values)} == row
            with ZipFile(path("_folder_labels.docx")) as doc:
                folders = (path("_folder_rows.csv").read_bytes(), doc.read("word/document.xml"))
            if baseline is None:
                baseline = folders
            assert baseline == folders
