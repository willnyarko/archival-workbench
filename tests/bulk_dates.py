"""Verify the packaged Yale route preserves a component's additional bulk date."""

import argparse
import csv
import sys
import tempfile
from pathlib import Path
from xml.etree import ElementTree

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--resources", type=Path, required=True)
resources = parser.parse_args().resources.resolve()
sys.path.insert(0, str(resources / "application"))
from workflow import Workbench, YALE

with tempfile.TemporaryDirectory() as scratch:
    home = Path(scratch)
    source = home / "component-dates.csv"
    with source.open("w", encoding="utf-8", newline="") as stream:
        csv.writer(stream).writerows([
            ["depth", "level", "title", "year_begin", "year_end", "date_type"],
            ["Level number", "Level type", "Title", "Year begin", "Year end", "Date type"],
            ["1", "series", "Correspondence", "1970", "1990", ""],
            ["0", "", "", "1975", "", "bulk"],
            ["1", "series", "Photographs", "1995", "", ""],
        ])
    app = Workbench(resources, home)
    app.load(source)
    prepared = app.run(YALE, "prepare", {})
    assert not prepared.blocked, prepared.notes
    ead, = (f for f in prepared.files if f.name.endswith("-aspace-ready.xml"))
    first, second = ElementTree.parse(ead).findall(".//{*}c/{*}did")
    dates = first.findall("{*}unitdate")
    assert [(d.get("type"), d.get("normal")) for d in dates] == [
        ("inclusive", "1970/1990"), ("bulk", "1975")
    ]
    assert second.find("{*}unitdate").get("normal") == "1995"

    app.load(ead)
    flattened = app.run(YALE, "flatten", {})
    assert not flattened.blocked, flattened.notes
    sheet, = (f for f in flattened.files if f.name.endswith("-spreadsheet.csv"))
    with sheet.open(encoding="utf-8-sig", newline="") as stream:
        records = csv.DictReader(stream)
        next(records)  # Staff labels.
        first, additional, second = records
    assert (first["title"], second["title"]) == ("Correspondence", "Photographs")
    assert (additional["depth"], additional["date_type"], additional["year_begin"], additional["year_end"]) == (
        "0", "bulk", "1975", ""
    )

print("PASS: packaged Yale preparation and re-export preserve the bulk year and its owner.")
