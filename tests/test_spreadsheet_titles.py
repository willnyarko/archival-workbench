"""What staff see on labels made from marked spreadsheet titles."""

import csv
from io import BytesIO, StringIO
from pathlib import Path

from docx import Document
import pytest

from workflow import NATIVE, YALE, Workbench


@pytest.mark.parametrize("native", [False, True], ids=["yale-custom", "aspace-native"])
def test_spreadsheet_titles_on_labels(tmp_path, native):
    source = tmp_path / "titles.csv"
    if native:
        columns = ["ArchivesSpace field code", "title", "indicator_1", "indicator_2", "collection_id",
                   "level", "hierarchy"]
        marked = "Notes for <title>Practice &amp; Play</title> and <title>Workshop</title>"
        prefix = ""
    else:
        columns = ["collection_name", "title", "top_ind", "child_ind", "call_number", "level", "depth"]
        marked = "Notes for <TITLE>Practice & Play</TITLE> and <title>Workshop</title>"
        prefix = "The <title>Workshop</title> papers"

    # Preserve the whole field when a span is malformed, unsupported or blank.
    unchanged = [
        "Plain &amp; literal",
        "Unclosed <title>span",
        "<title>Outer <title>inner</title></title>",
        "<title>Work</title> and <unknown>text</unknown>",
        "<title></title>",
        "<title>   </title>",
        "Notes for <title>Work</title> and <title> \t </title>",
    ]
    if native:
        unchanged.append("<title>A & B</title>")
        unchanged.append("<title>&#32;</title>")
    with source.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(columns)
        writer.writerow([prefix, "Series I. <title>Notebook</title>", "", "", "MS 7", "series", 1])
        for number, field in enumerate([marked, *unchanged], 1):
            writer.writerow([prefix, field, 7, number, "MS 7", "file", 2])
    original = source.read_bytes()
    expected = ["Notes for Practice & Play and Workshop", *unchanged]

    app = Workbench(Path(__file__).resolve().parents[1], tmp_path)
    route = NATIVE if native else YALE
    assert app.load(source)["kind"] == route
    result = app.run(route, "labels", {"labels": "both", "formats": ["word", "csv"]})
    assert not result.blocked, result.notes
    check_labels({f.name: f.read_bytes() for f in result.files}, expected, native)
    assert source.read_bytes() == original


def check_labels(files, expected, native):
    def read(suffix):
        return next(data for name, data in files.items() if name.endswith(suffix))

    def rows(suffix):
        return list(csv.DictReader(StringIO(read(suffix).decode("utf-8-sig"))))

    def cells(suffix):
        doc = Document(BytesIO(read(suffix)))
        return [cell.text for table in doc.tables for row in table.rows for cell in row.cells]

    folders = rows("_folder_rows.csv")
    assert [row["FOLDER TITLE"] for row in folders] == expected
    assert [(row["BOX"], row["FOLDER"]) for row in folders] == [
        ("7", str(i)) for i in range(1, len(expected) + 1)
    ]
    folder_cells = cells("_folder_labels.docx")
    assert all(any(title in cell for cell in folder_cells) for title in expected)
    box, = rows("_box_rows.csv")
    assert (box["BOX"], box["SERIES_1"]) == ("7", "Series I. Notebook")
    box_cells = cells("_box_labels.docx")
    assert any("Series I. Notebook" in cell for cell in box_cells)
    if not native:
        assert {row["COLLECTION"] for row in [*folders, box]} == {"The Workshop papers"}
        for labels in (folder_cells, box_cells):
            assert any("The Workshop papers" in cell for cell in labels)
