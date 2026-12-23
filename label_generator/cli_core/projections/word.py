"""Write the label sheets as Word files, laid out to the sheets in ``config/label_sheets.toml``."""

from __future__ import annotations

from pathlib import Path
from typing import Optional

from docx import Document
from docx.enum.table import WD_CELL_VERTICAL_ALIGNMENT, WD_ROW_HEIGHT_RULE, WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_BREAK
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Inches, Pt
from docx.table import _Cell

from label_generator.cli_core.lrr.box_kinds import STOCKS, group_boxes_by_kind
from label_generator.cli_core.models.lrr import BoxLRR, FolderLRR, LrrBundle
from label_generator.cli_core.projections.label_content import (
    BOX_LINE_PT, ancestor_chain, box_folder_line, box_heading, box_range_text, folder_top_pt, full_box_lines,
)
from label_generator.cli_core.projections.label_sheets import FOLDER_SHEET, SHEET_SPECS
from label_generator.cli_core.projections.options import DEFAULT_RENDER_OPTIONS, BoxKind, RenderOptions
from label_generator.cli_core.projections.typography import typography


def write_word_outputs(
    bundle: LrrBundle,
    output_dir: Path,
    stem: str,
    *,
    options: Optional[RenderOptions] = None,
) -> list[Path]:
    """Write the folder and box labels as Word files in ``output_dir`` and return their paths."""
    opts = options or DEFAULT_RENDER_OPTIONS
    output_dir.mkdir(parents=True, exist_ok=True)
    paths: list[Path] = []

    if bundle.folders:
        folder_suffix = "_left_labels" if opts.folder_layout == "left" else "_folder_labels"
        folder_path = output_dir / f"{stem}{folder_suffix}.docx"
        render_folder_docx(bundle, layout=opts.folder_layout).save(str(folder_path))
        paths.append(folder_path)

    groups = group_boxes_by_kind(bundle.boxes, choice=opts.box_kind)
    for kind, boxes in groups.items():
        stock = STOCKS[kind]
        box_path = output_dir / f"{stem}{stock.suffix}.docx"
        render_box_docx(boxes, kind=kind).save(str(box_path))
        paths.append(box_path)

    return paths


def render_folder_docx(bundle: LrrBundle, *, layout: str = "regular") -> Document:
    """The folder labels as a Word document laid out for the folder sheet."""
    spec = SHEET_SPECS[FOLDER_SHEET]
    doc = Document()
    # Single spacing leaves room for a date below a wrapped folder title.
    doc.styles["Normal"].paragraph_format.line_spacing = 1.0
    _setup_page(doc, spec)
    if layout == "left":
        _paginate_folder_left(doc, spec, list(bundle.folders))
    else:
        _paginate_folder_regular(doc, spec, list(bundle.folders))
    return doc


def render_box_docx(boxes: list[BoxLRR], *, kind: BoxKind = "full") -> Document:
    """The box labels as a Word document laid out for the sheet of the given kind of box."""
    stock = STOCKS[kind]
    spec = SHEET_SPECS[stock.sheet]
    doc = Document()
    _setup_page(doc, spec)
    _paginate_boxes(doc, spec, boxes, vertical=stock.vertical, type_=typography()["box"][kind])
    return doc


def _setup_page(doc: Document, spec: dict) -> None:
    """Set the page size and margins to the sheet's."""
    section = doc.sections[0]
    section.page_width = Inches(spec["page_width_in"])
    section.page_height = Inches(spec["page_height_in"])
    section.left_margin = Inches(spec["margin_side_in"])
    section.right_margin = Inches(spec["margin_side_in"])
    section.top_margin = Inches(spec["margin_top_in"])
    section.bottom_margin = Inches(0)  # the labels run to the foot of the sheet


def _configure_table(table, spec: dict) -> None:
    """Fix the label table's column widths and row height to the sheet's."""
    table.autofit = False
    table.alignment = WD_TABLE_ALIGNMENT.CENTER
    w = spec["label_width_in"]
    g = spec["gutter_in"]
    h = spec["label_height_in"]
    col_widths = [w, g, w]
    # Readers use the table grid as well as the widths on individual cells.
    for column, width in zip(table.columns, col_widths):
        column.width = Inches(width)
    for row in table.rows:
        row.height = Inches(h)
        row.height_rule = WD_ROW_HEIGHT_RULE.EXACTLY
        for i, cell in enumerate(row.cells):
            cell.width = Inches(col_widths[i])


def _thin_paragraph(doc: Document):
    """A paragraph one point tall: Word needs one between tables and after the last,
    and a full-height one would push a full sheet onto an extra, blank page."""
    para = doc.add_paragraph()
    fmt = para.paragraph_format
    fmt.space_before = fmt.space_after = Pt(0)
    fmt.line_spacing = Pt(1)
    return para


def _sheets(doc: Document, spec: dict, items: list, per_page: int):
    """One label table per page, yielded with the items it holds."""
    chunks = [items[i : i + per_page] for i in range(0, len(items), per_page)] or [[]]
    for index, chunk in enumerate(chunks):
        if index:
            _thin_paragraph(doc).add_run().add_break(WD_BREAK.PAGE)
        table = doc.add_table(rows=spec["rows"], cols=3)
        _configure_table(table, spec)
        yield table, chunk
    _thin_paragraph(doc)


def _slot(spec: dict, i: int) -> tuple[int, int]:
    """Table row and column of the i-th label: content | gutter | content."""
    r, slot = divmod(i, spec["cols"])
    return r, 0 if slot == 0 else 2


def _paginate_folder_regular(doc: Document, spec: dict, items: list[FolderLRR]) -> None:
    for table, chunk in _sheets(doc, spec, items, spec["rows"]):
        for i, item in enumerate(chunk):
            top = folder_top_pt(item, paired=True)
            left, _, right = table.rows[i].cells
            _cell_margins(left, top=top)
            _cell_margins(right, top=top)
            _fill_folder_left_cell(left, item)
            _fill_folder_right_cell(right, item)


def _paginate_folder_left(doc: Document, spec: dict, items: list[FolderLRR]) -> None:
    for table, chunk in _sheets(doc, spec, items, spec["cols"] * spec["rows"]):
        for i in range(0, len(chunk), spec["cols"]):
            row = chunk[i : i + spec["cols"]]
            top = folder_top_pt(*row, paired=False)
            for j, item in enumerate(row):
                cell = table.cell(*_slot(spec, i + j))
                _cell_margins(cell, top=top)
                _fill_folder_left_cell(cell, item)


def _paginate_boxes(doc: Document, spec: dict, items: list[BoxLRR], *, vertical: bool, type_: dict) -> None:
    for table, chunk in _sheets(doc, spec, items, spec["cols"] * spec["rows"]):
        for i, item in enumerate(chunk):
            cell = table.cell(*_slot(spec, i))
            if vertical:
                _set_vertical_text(cell)
            if spec == SHEET_SPECS[STOCKS["full"].sheet] and not vertical:
                _fill_full_box(cell, item, type_)
            else:
                cell.vertical_alignment = WD_CELL_VERTICAL_ALIGNMENT.CENTER
                _fill_box_cell(cell, item, type_)


def _set_vertical_text(cell: _Cell) -> None:
    """Turn a cell's text a quarter turn, for boxes labelled on their short edge."""
    tc = cell._tc
    tcPr = tc.get_or_add_tcPr()
    text_dir = OxmlElement("w:textDirection")
    text_dir.set(qn("w:val"), "btLr")
    tcPr.append(text_dir)


def _line(
    cell: _Cell,
    text: str,
    *,
    type_: dict,
    center: bool = False,
    first: bool = False,
) -> None:
    """Add one line of text to a cell in the label's font and size."""
    para = cell.paragraphs[0] if first else cell.add_paragraph()
    para.paragraph_format.space_before = Pt(0)
    para.paragraph_format.space_after = Pt(0)
    if center:
        para.alignment = WD_ALIGN_PARAGRAPH.CENTER
    run = para.add_run(text or "")
    run.font.size = Pt(type_["size"])
    run.font.name = type_["font"]


def _fill_folder_left_cell(cell: _Cell, row: FolderLRR) -> None:
    """Fill the left folder label: call number, box and folder, collection, series."""
    t = typography()["folder"]
    _line(cell, str(row.call_number), type_=t, first=True)
    _line(cell, box_folder_line(row), type_=t)
    _line(cell, str(row.collection), type_=t)
    if row.series:
        _line(cell, row.series, type_=t)


def _fill_folder_right_cell(cell: _Cell, row: FolderLRR) -> None:
    """Fill the right folder label: ancestors, folder title, dates."""
    t = typography()["folder"]
    lines = (ancestor_chain(row), row.folder_title, row.folder_dates)
    for index, text in enumerate(filter(None, lines)):
        _line(cell, text, type_=t, first=index == 0)


def _fill_box_cell(cell: _Cell, row: BoxLRR, t: dict) -> None:
    """Fill one box label: repository, collection, call number, series, box, folders."""
    _line(cell, str(row.repository), type_=t, center=True, first=True)
    _line(cell, str(row.collection), type_=t, center=True)
    _line(cell, str(row.call_number), type_=t, center=True)
    if row.series:
        _line(cell, row.series, type_=t, center=True)
    _line(cell, box_heading(row), type_=t, center=True)
    folders = box_range_text(row)
    if folders:  # a box label without folders ends at the box line
        _line(cell, folders, type_=t, center=True)


def _cell_margins(cell: _Cell, **points: float) -> None:
    """Use cell margins because Word can suppress space before a first paragraph."""
    margins = OxmlElement("w:tcMar")
    for side, value in points.items():
        margin = OxmlElement(f"w:{side}")
        margin.set(qn("w:w"), str(Pt(value).twips))
        margin.set(qn("w:type"), "dxa")
        margins.append(margin)
    cell._tc.get_or_add_tcPr().append(margins)


def _fill_full_box(cell: _Cell, row: BoxLRR, face: dict) -> None:
    lines = full_box_lines(row, box_range_text(row))
    _cell_margins(cell, top=lines[0][2], left=8, right=8)
    for i, (_, text, _) in enumerate(lines):
        _line(cell, text, type_=face, center=True, first=i == 0)
        fmt = cell.paragraphs[-1].paragraph_format
        fmt.line_spacing = Pt(BOX_LINE_PT)
        if i + 1 < len(lines):
            fmt.space_after = Pt(lines[i + 1][2])
