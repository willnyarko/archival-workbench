"""Word and HTML alignment within the folder and full-size box grids."""

from dataclasses import replace

from label_generator.cli_core.models.lrr import BoxLRR, FolderLRR, LrrBundle
from label_generator.projections.html import render_box_html, render_folder_html
from label_generator.projections.options import RenderOptions
from label_generator.projections.word import render_box_docx, render_folder_docx


def test_standard_box_layout_and_optional_range():
    row = BoxLRR("Example Archives", "Example papers", "MS 12", "2", "3 folders",
                 "1", "3", all_series=["Series II. Photographs"])
    document = render_box_docx([row])
    table = document.tables[0]
    assert [col.width.twips for col in table.columns] == [5760, 270, 5760]
    assert [r.height.twips for r in table.rows] == [4800] * 3
    section = document.sections[0]
    assert (section.top_margin.twips, section.left_margin.twips) == (720, 225)
    assert _top_margin(table.cell(0, 0)) == ["374"]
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
    assert 'class="repository" style="padding-top:18.7pt"' in proof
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


def _top_margin(cell):
    return cell._tc.xpath("./w:tcPr/w:tcMar/w:top/@w:w")


def test_paired_folder_insets_follow_the_busier_side_without_moving_the_grid():
    short = FolderLRR("Papers", "MS 12", "1", "3", None, ["Series I", "Letters"], "Title", "1934")
    five = replace(short, collection="Papers\ncontinued")
    six = replace(short, folder_title="One\nTwo\nThree\nFour")
    wrapped = replace(short, folder_title="Preliminary plans for the annual exhibition " * 5)
    batch = LrrBundle(folders=[short, five, six, wrapped] + [short] * 7)
    doc = render_folder_docx(batch)
    assert len(doc.tables) == 2
    assert (doc.sections[0].top_margin.twips, doc.sections[0].left_margin.twips) == (720, 225)
    for table in doc.tables:
        assert [c.width.twips for c in table.columns] == [5760, 270, 5760]
        assert [r.height.twips for r in table.rows] == [1440] * 10
    for i, top in enumerate(("216", "144", "30", "30")):
        left, gutter, right = doc.tables[0].rows[i].cells
        assert _top_margin(left) == _top_margin(right) == [top]
        assert _top_margin(gutter) == []
    assert _top_margin(doc.tables[1].cell(0, 2)) == ["216"]
    assert doc.tables[0].cell(2, 2).paragraphs[-1].text == "1934"
    assert doc.tables[0].cell(2, 2).paragraphs[-1].runs[0].font.size.pt == 10
    proof = render_folder_html(batch)
    assert proof.count("--folder-top:10.8pt") == 8
    assert proof.count("--folder-top:7.2pt") == 1
    assert proof.count("--folder-top:1.5pt") == 2
    assert "padding-top: var(--folder-top)" in proof


def test_left_only_insets_follow_the_two_printed_cells_even_on_a_partial_sheet():
    short = FolderLRR("Papers", "MS 12", "1", "3", None, ["Series I"], "Unprinted\n" * 6)
    long = replace(short, collection="Papers\ncontinued\nagain")
    batch = LrrBundle(folders=[short, long] + [short] * 19)
    first, last = render_folder_docx(batch, layout="left").tables
    assert _top_margin(first.cell(0, 0)) == _top_margin(first.cell(0, 2)) == ["30"]
    assert _top_margin(first.cell(1, 2)) == _top_margin(last.cell(0, 0)) == ["216"]
    assert last.cell(0, 2).text == ""
    proof = render_folder_html(batch, options=RenderOptions(folder_layout="left"))
    assert proof.count("--folder-top:1.5pt") == 1
    assert 'class="folder-left-row" style="height:1.0in;--folder-top:10.8pt"' in proof
