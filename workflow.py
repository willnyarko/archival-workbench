"""Run the current archival transformations and label rules in one local workspace."""

from __future__ import annotations

import csv
from dataclasses import dataclass, field
from datetime import date, datetime
from pathlib import Path
import os
import re
import shutil
import subprocess
import tempfile
from urllib.parse import unquote, urlsplit

from lxml import etree, html
from openpyxl import load_workbook
from label_generator.cli_core.readers.detect import detect_input_kind
from label_generator.pipeline import analyze, generate
from label_generator.projections.options import RenderOptions

YALE = "yale-custom"
NATIVE = "aspace-native"
IDENTITY_COLUMNS = {"collection_name": "Collection name", "call_number": "Call number"}
ACTIONS = {
    "validate": ("validate-input", "validation.xml"),
    "tree": ("generate-tree-preview", "tree.html"),
    "ead": ("generate-aspace-ead", "aspace-ready.xml"),
    "flatten": ("generate-spreadsheet-from-ead", "spreadsheet.csv"),
    "pdf": ("generate-pdf", "review.pdf"),
    "marc": ("generate-marcxml", "marc.xml"),
}


@dataclass(frozen=True)
class Source:
    original: Path
    input: Path
    kind: str
    workbook_header_row: int | None = None


@dataclass
class Result:
    folder: Path
    files: list[Path] = field(default_factory=list)
    notes: list[str] = field(default_factory=list)
    blocked: bool = False


def xml(path):
    return etree.parse(str(path), etree.XMLParser(resolve_entities=False, load_dtd=False, no_network=True))


# Each marker belongs to one collection value. Keep the XPath scope narrow so
# component-level measurements and dates cannot become collection description.
IMPORT_FIELDS = {
    "collection_name": "{*}archdesc/{*}did/{*}unittitle",
    "call_number": "{*}archdesc/{*}did/{*}unitid",
    "col_date_expr": "{*}archdesc/{*}did/{*}unitdate",
    "col_extent_no": "{*}archdesc/{*}did/{*}physdesc/{*}extent",
    "col_language": "{*}archdesc/{*}did/{*}langmaterial/{*}language",
    "ead_id": "{*}eadheader/{*}eadid",
    "fa_language": "{*}eadheader/{*}profiledesc/{*}langusage/{*}language",
    "fa_script": "{*}eadheader/{*}profiledesc/{*}langusage/{*}language",
}


def remove_import_defaults(root):
    for field, path in IMPORT_FIELDS.items():
        for node in root.findall(path):
            for marker in node.xpath("processing-instruction('workbench-default')"):
                name, _, encoded = (marker.text or "").partition(" ")
                if name != field:
                    continue
                original = unquote(encoded)
                attribute = {"fa_script": "scriptcode", "fa_language": "langcode", "col_language": "langcode"}.get(field)
                if attribute and node.get(attribute) == original:
                    del node.attrib[attribute]
                if field != "fa_script" and not node.xpath("*") and node.xpath("normalize-space(.)") == original:
                    node.text = None
                    for child in node:
                        child.tail = None
                # Empty date and extent nodes can be interpreted as catalog facts
                # by an EAD reader. Preserve any additional description on the node.
                if field == "col_date_expr" and not node.get("normal") and not node.xpath("normalize-space(.)"):
                    node.getparent().remove(node)
                elif field == "col_extent_no" and not node.xpath("normalize-space(.)") and not node.attrib:
                    parent = node.getparent()
                    parent.remove(node)
                    if not len(parent) and not parent.attrib and not (parent.text or "").strip():
                        parent.getparent().remove(parent)
                break


def staging_identity(code, value):
    if code == "collection_name":
        return value == "UNNAMED-COLLECTION"
    return re.fullmatch(r"NO-CALL-NUMBER-[0-9]+", value) is not None


def workbook_csv(original, target):
    book = load_workbook(original, read_only=True)
    try:
        if "Data" not in book.sheetnames:
            raise ValueError("Choose an ArchivesSpace importer workbook containing a Data sheet.")
        rows = book["Data"].iter_rows()
        header = next(
            (row for row in rows if row and str(row[0].value).lower().startswith("archivesspace field code")),
            None,
        )
        if not header:
            raise ValueError("The Data sheet has no ArchivesSpace field-code row.")
        with target.open("w", newline="", encoding="utf-8") as stream:
            writer = csv.writer(stream)
            writer.writerow(cell.value for cell in header)
            for row in rows:
                if any(cell.data_type == "f" for cell in row):
                    raise ValueError(
                        "Save a values-only CSV from the Data sheet so formula results can be reviewed."
                    )
                values = []
                for cell in row:
                    value = cell.value
                    if isinstance(value, datetime) and value.time() == datetime.min.time():
                        value = value.date()
                    values.append(value.isoformat() if isinstance(value, date) else value)
                writer.writerow(values)
        return header[0].row
    finally:
        book.close()


def classify(path):
    if path.suffix.lower() in {".xml", ".ead"}:
        doc = xml(path)
        dtd = doc.docinfo.internalDTD
        if doc.docinfo.system_url or (dtd is not None and list(dtd.iterentities())):
            raise ValueError(
                "Export the finding aid as standalone XML with no external DTD or entity references."
            )
        root = etree.QName(doc.getroot())
        if root.namespace == "http://www.loc.gov/MARC21/slim" and root.localname in {"record", "collection"}:
            return "marcxml"
        if root.localname == "ead":
            return "ead"
        raise ValueError("Choose an EAD2002 or EAD3 finding aid or a MARCXML record.")
    if path.suffix.lower() != ".csv":
        raise ValueError("Choose a Yale Custom CSV, native importer CSV or workbook, or EAD XML.")
    try:
        with path.open(encoding="utf-8-sig", newline="") as stream:
            codes = [v.strip().lower() for v in next(csv.reader(stream), [])]
    except UnicodeDecodeError:
        detect_input_kind(path)
        return "labels"
    if codes and codes[0].startswith("archivesspace field code"):
        return NATIVE
    if "hierarchy" in codes and {"ead", "res_uri"} & set(codes):
        raise ValueError('Put the ArchivesSpace field-code header row first. Its first cell must contain “ArchivesSpace field code”.')
    if {"depth", "level"} & set(codes) or {"collection_name", "call_number"} <= set(codes):
        return YALE
    # Label Generator also accepts certain older and reduced spreadsheets.
    if detect_input_kind(path) in {"yale-csv", "native-csv"}:
        return "labels"
    raise ValueError("The CSV headers do not match a supported spreadsheet.")


def review_links(folder, source):
    """Make saved reports portable and keep temporary workspace paths out of links."""
    for page in folder.glob("*.html"):
        doc = html.parse(str(page))
        for link in doc.xpath("//a[@href]"):
            href = link.get("href", "")
            if href.startswith("file:"):
                name = Path(unquote(urlsplit(href).path)).name
                if name == source.name:
                    link.text = source.name
                    link.attrib.pop("href", None)
                elif (folder / name).is_file():
                    link.set("href", Path(name).as_posix())
                else:
                    link.attrib.pop("href", None)
        page.write_bytes(etree.tostring(doc, method="html", encoding="utf-8", doctype="<!DOCTYPE html>"))


def findings(report, source):
    document = xml(report)
    root = document.getroot()
    if root.tag != "validation-report":
        raise ValueError("The processor did not produce a validation report.")
    errors = int(root.get("errors", root.get("error-count", "0")))
    if source.workbook_header_row is not None:
        root.set("source", source.original.name)
        root.set("sheet", "Data")
        for issue in root.findall("issue[@row]"):
            row = issue.get("row")
            if row.isdecimal():
                issue.set("row", str(int(row) + source.workbook_header_row - 1))
        document.write(report, xml_declaration=True, encoding="UTF-8")
    notes = []
    for issue in root.findall("issue"):
        label = issue.get("severity", "finding").capitalize()
        row = issue.get("row")
        message = " ".join(part.strip() for part in issue.itertext() if part.strip())
        field_label = issue.get("label")
        location = ["row " + row] if row and row.isdecimal() else []
        if field_label:
            location.append(field_label)
        notes.append(" · ".join([label, *location, message]))
    return errors, notes


class Workbench:
    def __init__(self, resources: Path, workspace: Path):
        self.resources = resources
        self.workspace = workspace
        self.source: Source | None = None

    def load(self, path: Path):
        home = Path(tempfile.mkdtemp(dir=self.workspace))
        try:
            original = home / path.name
            shutil.copyfile(path, original)
            working = original
            workbook_header_row = None
            if path.suffix.lower() == ".xlsx":
                working = home / (path.stem + ".csv")
                workbook_header_row = workbook_csv(original, working)
            elif path.suffix.lower() == ".ead":
                working = home / (path.stem + ".xml")
                shutil.copyfile(original, working)
            kind = classify(working)
        except Exception:
            shutil.rmtree(home)
            raise
        self.source = Source(original, working, kind, workbook_header_row)
        return {
            "name": original.name,
            "kind": kind,
            "ead2002": kind == "ead"
            and etree.QName(xml(working).getroot()).namespace in {None, "urn:isbn:1-931666-22-9"},
        }

    def _identity_sheet(self):
        if self.source is None or self.source.kind != YALE:
            raise ValueError("Open the original Yale Custom CSV to complete its collection identity.")
        with self.source.input.open(encoding="utf-8-sig", newline="") as stream:
            rows = list(csv.reader(stream, strict=True))
        if len(rows) < 3 or not any(any(cell.strip() for cell in row) for row in rows[2:]):
            raise ValueError("The sheet needs its two header rows and a description row.")
        codes = rows[0]
        if any(len(row) != len(codes) for row in rows[1:] if any(row)) or len(rows[1]) != len(codes):
            raise ValueError("Check the sheet’s column counts before completing its identity.")
        values = {}
        for code, label in IDENTITY_COLUMNS.items():
            if codes.count(code) > 1:
                raise ValueError(f"The sheet has more than one {label} column.")
            entries = set()
            if code in codes:
                column = codes.index(code)
                entries = {row[column].strip() for row in rows[2:] if len(row) > column and row[column].strip()}
            if len(entries) > 1:
                raise ValueError(f"The sheet has conflicting values for {label}. Review them in the source.")
            values[code] = next(iter(entries), "")
        return rows, values

    def collection_identity(self):
        return self._identity_sheet()[1]

    def _complete_identity(self, folder, options):
        rows, existing = self._identity_sheet()
        missing = [code for code in IDENTITY_COLUMNS if not existing[code]]
        if not missing:
            raise ValueError("The sheet already supplies the collection title and call number.")
        first = next(row for row in rows[2:] if any(cell.strip() for cell in row))
        for code in missing:
            value = str(options.get(code) or "").strip()
            if not value or staging_identity(code, value):
                raise ValueError(f"Enter the collection’s actual {IDENTITY_COLUMNS[code].lower()}.")
            if code not in rows[0]:
                width = len(rows[0])
                rows[0].append(code)
                rows[1].append(IDENTITY_COLUMNS[code])
                for row in rows[2:]:
                    if len(row) == width:
                        row.append("")
            first[rows[0].index(code)] = value
        source = self.source.input
        out = folder / (source.stem + "-identified.csv")
        with source.open("rb") as stream:
            encoding = "utf-8-sig" if stream.read(3) == b"\xef\xbb\xbf" else "utf-8"
        with out.open("w", encoding=encoding, newline="") as stream:
            csv.writer(stream).writerows(rows)
        return Result(folder, [out], ["Save the corrected sheet. Choose Use as source on the CSV, then Generate EAD for ArchivesSpace import."])

    def transform(self, route, action, folder, description, target_uri="", *, output_stem=None):
        source = description.input
        src = self.resources / "routes" / route / "src"
        entry = src / "xslt/entrypoints"
        tools = self.resources / "processors"
        java = tools / "jre/bin" / ("java.exe" if os.name == "nt" else "java")
        style, suffix = ACTIONS[action]
        out = folder / f"{output_stem or source.stem}-{suffix}"
        principal = out.with_suffix(".fo") if action == "pdf" else out
        direct = route == NATIVE and action == "flatten"
        args = []
        if direct:
            args.append("target-resource-uri=" + target_uri.strip())
        else:
            args.append("input-uri=" + source.as_uri())
        if route == YALE:
            args.append("output-base-uri=" + folder.as_uri() + "/")
        if action == "ead":
            args.append("external-schema-validation=true")
        self._saxon(
            source if direct else entry / "current-file.xml", entry / (style + ".xsl"), principal, args
        )
        report = folder / (source.stem + "-validation.xml")
        result = Result(folder)
        if report.exists():
            errors, result.notes = findings(report, description)
            result.blocked = bool(errors)
        if action in {"ead", "marc"} and not result.blocked:
            schema_path = "standard/ead2002/ead.xsd" if action == "ead" else "standard/marcxml/MARC21slim.xsd"
            schema_root = src if action == "ead" else self.resources / "routes" / NATIVE / "src"
            schema = etree.XMLSchema(xml(schema_root / "schemas" / schema_path))
            try:
                schema.assertValid(xml(out))
            except etree.DocumentInvalid as error:
                result.blocked = True
                result.notes.append("Schema validation stopped preparation. " + str(error))
            if action == "ead":
                self._record_schema(report, result, out)
            elif description.kind == NATIVE:
                result.notes.append(
                    "Partial collection draft from component rows. Open the Resource EAD to include "
                    "its collection title, dates, extent and language before cataloging."
                )
            elif description.kind == "ead" and xml(source).xpath(
                "boolean(/*[@audience='internal'] | /*/*[local-name()='archdesc'][@audience='internal']"
                " | /*/*[local-name()='archdesc']/*[local-name()!='dsc']/descendant-or-self::*[@audience='internal'])"
            ):
                result.notes.append(
                    "The EAD marks collection description as internal. Review its audience markings before sharing this MARC draft."
                )
        if result.blocked:
            if action not in {"validate", "tree"}:
                principal.unlink(missing_ok=True)
        elif action == "pdf":
            classpath = os.pathsep.join(str(tools / "fop" / path) for path in ("build/*", "lib/*"))
            command = [str(java), "-Djava.awt.headless=true", "-cp", classpath, "org.apache.fop.cli.Main"]
            if route == YALE:
                command.extend(["-c", str(src / "config/pdf-fop.xconf")])
            self._processor([*command, "-fo", str(principal), "-pdf", str(out)], folder)
            principal.unlink()
        if not result.blocked and (not out.is_file() or not out.stat().st_size):
            raise ValueError(f"No usable {action} output was produced.")
        review_links(folder, source)
        result.files = sorted(f for f in folder.iterdir() if f.is_file())
        return result

    def _ead_marc(self, route, folder, source):
        doc = xml(source.input)
        root = doc.getroot()
        versions = root.xpath("processing-instruction('workbench-import')")
        problem = None
        if versions and [v.text for v in versions] != ["1"]:
            problem = "Open the source sheet and choose Generate EAD for ArchivesSpace import with this version of Archival Workbench."
        elif versions:
            remove_import_defaults(root)

        missing = []
        legacy_import = not versions and any(
            node.xpath("normalize-space(.)") == "DATE-NOT-PROVIDED"
            for node in root.findall(IMPORT_FIELDS["col_date_expr"])
        )
        for field, label in (("collection_name", "collection title"), ("call_number", "call number")):
            values = (node.xpath("normalize-space(.)") for node in root.findall(IMPORT_FIELDS[field]))
            value = next((text for text in values if text), "")
            # Older imports used these two reserved values in their respective fields.
            legacy_default = not versions and staging_identity(field, value)
            if legacy_default:
                legacy_import = True
            if not value or legacy_default:
                missing.append(label)
        if missing:
            problem = "Supply the " + " and ".join(missing) + " in the collection description before generating MARCXML."
        if legacy_import or (versions and missing):
            instructions = ["Open the original Yale Custom sheet."]
            if missing:
                instructions.append("Choose Complete collection identity, save the corrected sheet, and choose Use as source on the CSV.")
            instructions.append("Choose Generate EAD for ArchivesSpace import. Save the new EAD and reopen it to generate MARCXML.")
            problem = " ".join([problem or "This older import EAD contains generated values.", *instructions])
        if problem:
            finding = folder / "Validation findings.txt"
            finding.write_text(problem + "\n", encoding="utf-8")
            return Result(folder, [finding], [problem], blocked=True)
        if not versions:
            return self.transform(route, "marc", folder, source)
        with tempfile.TemporaryDirectory(dir=self.workspace) as scratch:
            catalog_source = Path(scratch) / source.input.name
            doc.write(str(catalog_source), encoding="UTF-8", xml_declaration=True)
            return self.transform(route, "marc", folder, Source(source.original, catalog_source, "ead"))

    def _saxon(self, source, style, output, params=()):
        tools = self.resources / "processors"
        java = tools / "jre/bin" / ("java.exe" if os.name == "nt" else "java")
        self._processor(
            [
                str(java),
                "-Djava.awt.headless=true",
                "-Djavax.xml.accessExternalDTD=",
                "-cp",
                str(tools / "saxon/*"),
                "net.sf.saxon.Transform",
                f"-s:{source}",
                f"-xsl:{style}",
                f"-o:{output}",
                *params,
            ],
            output.parent,
        )

    def _record_schema(self, report, result, output):
        doc = xml(report)
        root = doc.getroot()
        for check in doc.xpath("//check[@concept='output-schema']"):
            check.set("status", "blocked" if result.blocked else "passed")
        if result.blocked:
            root.set("errors", str(int(root.get("errors", "0")) + 1))
            root.set("status", "fail")
            issue = etree.SubElement(
                root, "issue", severity="error", id="format-invalid", concept="output-schema", layer="format"
            )
            etree.SubElement(issue, "found").text = result.notes[-1]
            etree.SubElement(issue, "action").text = "Review the finding before preparing an import file."
        doc.write(str(report), encoding="utf-8", xml_declaration=True)
        self._saxon(
            report,
            self.resources / "application/schema-report.xsl",
            report.with_suffix(".html"),
            ["ead-link=" + ("" if result.blocked else output.name)],
        )

    def _formal(self, folder, source, marc):
        src = self.resources / "routes" / (NATIVE if marc else YALE) / "src/schemas"
        schema_path = "standard/marcxml/MARC21slim.xsd" if marc else "standard/ead2002/ead.xsd"
        schema = etree.XMLSchema(xml(src / schema_path))
        valid = schema.validate(xml(source))
        notes = [str(error) for error in schema.error_log]
        files = []
        if not marc:
            svrl = folder / "schematron.xml"
            self._saxon(source, src / "local/schematron/ead2002-validator.xsl", svrl)
            failed = xml(svrl).xpath("//*[local-name()='failed-assert']")
            for node in failed:
                notes.append(f"{node.get('location', '')} · {' '.join(node.itertext()).strip()}")
            valid = valid and not failed
            files.append(svrl)
        if valid:
            notes.append(
                "MARCXML passed its schema." if marc else "EAD2002 passed its schema and Schematron rules."
            )
        report = folder / "Validation findings.txt"
        report.write_text("\n".join(notes) + "\n", encoding="utf-8")
        return Result(folder, [report, *files], notes, not valid)

    @staticmethod
    def _processor(args, cwd):
        process = subprocess.run(
            args,
            cwd=cwd,
            capture_output=True,
            text=True,
            errors="replace",
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
        )
        if process.returncode:
            raise ValueError((process.stderr or process.stdout).strip() or "The archival processor stopped.")

    def label_info(self, options):
        return self._analyze(options).summary()

    def _analyze(self, options):
        header = options.get("header_rows")
        first = int(options.get("first_folder") or 1)
        if first < 1:
            raise ValueError("Enter a positive starting folder number.")
        return analyze(
            self.source.input,
            numbering_preference=options.get("numbering") or None,
            first_folder=first,
            header_rows=int(header) if header else None,
            **{key: options.get(key) or None for key in ("collection", "call_number", "repository")},
        )

    def run(self, route, action, options):
        source = self.source
        if not source:
            raise ValueError("Open a source file first.")
        if action not in {"labels", "formal"}:
            if route not in (YALE, NATIVE) or source.kind not in (route, "ead"):
                raise ValueError("Choose the spreadsheet format that matches the source.")
            if action == "flatten" and source.kind != "ead":
                raise ValueError("Open an EAD export to create a spreadsheet.")
            if action in {"ead", "tree"} and route != YALE:
                raise ValueError("This action uses the Yale Custom route.")
            if action in {"ead", "prepare"} and source.kind == "ead":
                raise ValueError("Select a spreadsheet for import preparation.")
        folder = Path(tempfile.mkdtemp(dir=self.workspace))
        try:
            if action == "identity":
                return self._complete_identity(folder, options)
            if action == "formal":
                if source.kind == "ead" and etree.QName(xml(source.input).getroot()).namespace in {
                    None,
                    "urn:isbn:1-931666-22-9",
                }:
                    return self._formal(folder, source.input, False)
                if source.kind == "marcxml":
                    return self._formal(folder, source.input, True)
                raise ValueError("Select EAD2002 or MARCXML for this schema check.")
            if action == "labels":
                analysis = self._analyze(options)
                render = RenderOptions(
                    folder_layout=options.get("folder_layout", "regular"),
                    box_format=options.get("box_format", "auto"),
                    box_folder_text=options.get("box_folder_text", "omit"),
                )
                formats = options.get("formats", ["word", "csv"])
                if not formats or set(formats) - {"word", "csv", "html", "excel"}:
                    raise ValueError("Choose at least one label output format.")
                output = generate(
                    analysis,
                    folder,
                    labels=options.get("labels", "both"),
                    scope=options.get("scope", "all"),
                    choices=options.get("choices", ""),
                    formats=formats,
                    render_options=render,
                )
                return Result(folder, output.output_paths, [str(w) for w in output.warnings])
            if action == "prepare":
                return self._prepare(route, folder, source)
            if action == "marc" and source.kind == "ead":
                return self._ead_marc(route, folder, source)
            if action not in ACTIONS:
                raise ValueError("Choose an available action.")
            result = self.transform(route, action, folder, source, options.get("resource_uri", ""))
            if action == "flatten" and not result.blocked:
                originals = folder / "original"
                originals.mkdir()
                result.files.append(Path(shutil.copy2(source.original, originals)))
            return result
        except Exception:
            shutil.rmtree(folder)
            raise

    def _prepare(self, route, folder, source):
        result = Result(folder)
        review_input = source
        for action in ("ead", "tree", "pdf") if route == YALE else ("validate", "pdf"):
            step = folder / action
            step.mkdir()
            part = self.transform(
                route, action, step, review_input,
                output_stem=source.input.stem if action == "pdf" else None,
            )
            result.files.extend(part.files)
            result.notes.extend(note for note in part.notes if note not in result.notes)
            if part.blocked:
                result.blocked = True
                break
            if action == "ead":
                ead = next(path for path in part.files if path.name.endswith("-aspace-ready.xml"))
                review_input = Source(ead, ead, "ead")
        originals = folder / "original"
        originals.mkdir()
        result.files.append(Path(shutil.copy2(source.original, originals)))
        if not result.blocked:
            if route == NATIVE:
                guidance = (
                    "Open the existing Resource in ArchivesSpace. Select the intended loading location, "
                    "choose Load via Spreadsheet and run Only validate on the original sheet. "
                    "Review the findings before loading. Repeating a load adds the rows again."
                )
            else:
                guidance = (
                    "Compare the component count with your spreadsheet and review the tree and finding-aid PDF. "
                    "For an addition, check that both the prepared call number and finding-aid identifier differ "
                    "from the destination before importing the temporary Resource. "
                    "In ArchivesSpace TEST, choose Repository Settings > "
                    "Background Jobs > Create Jobs > Import Data, set Import Type to EAD, and select the "
                    "-aspace-ready.xml file in the ead folder. "
                    "The import creates a Resource. Review it before any production import or merge."
                )
            handoff = folder / "ArchivesSpace handoff.txt"
            handoff.write_text(guidance + "\n", encoding="utf-8")
            result.files.append(handoff)
            result.notes.insert(0, guidance)
        return result
