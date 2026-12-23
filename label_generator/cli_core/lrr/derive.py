"""Derive label-ready folder and box records (LRR) from a YCAR record.

Each terminal (or "leaf") component, that is, a c or cNN component of an EAD's <dsc>
(or a component row of a spreadsheet) with no component beneath it, yields one folder
row per physical folder it names. When no folder is stated, it yields one row per
folder its extent counts, or one row when its extent counts none. A leaf with no box
number takes box 10001. The rows are then ordered, numbered and de-duplicated, and
each box the leaves name gets a box row, filled in from the folders it holds.
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from typing import Iterator, Optional

from label_generator.cli_core.content import say
from label_generator.cli_core.lrr.numbering import _normalize_declared_folder, apply_numbering, stated_scheme
from label_generator.cli_core.models.lrr import MISSING_BOX_SENTINEL, BoxLRR, FolderLRR, LrrBundle, NumberingScheme, ParentFolder
from label_generator.cli_core.models.ycar import Container, YcarComponent, YcarRecord


@dataclass(frozen=True)
class _BoxSource:
    box: str
    container_type: Optional[str]
    series: str
    placeholder_box: bool


def derive_lrr(
    record: YcarRecord,
    *,
    numbering_preference: Optional[NumberingScheme] = None,
    first_folder: int = 1,
) -> LrrBundle:
    """Turn a YCAR record into the folder and box rows to print.

    One folder row per physical folder and one box row per box, for the whole
    collection. The folders are numbered by the scheme their stated numbers show,
    or else as ``numbering_preference`` says (see ``lrr/numbering.py``). Which of
    these rows are printed is decided afterwards (see ``lrr/selection.py``), so a
    label reads the same in every run.
    """
    bundle = LrrBundle()
    collection = record.primary_title()
    call_number = record.call_number()
    repository = record.repository_display()
    box_sources: list[_BoxSource] = []
    group_numbers: dict[Optional[int], int] = {}
    checked_parents: set[int] = set()
    parent_folders: list[ParentFolder] = []

    for ancestors, terminal in record.terminal_components():
        ancestor_values = _project_ancestors(ancestors)
        root = id(ancestors[0]) if ancestors else None
        if root not in group_numbers:
            bundle.aggregates.append(ancestor_values[0] if ancestors else None)
            group_numbers[root] = len(bundle.aggregates)
        # Read each parent's own assignments once, even with many leaves below it.
        # Only the terminal component supplies containers for the label rows.
        for parent in ancestors:
            if parent.containers and id(parent) not in checked_parents:
                checked_parents.add(id(parent))
                parent_folders.extend(_parent_folders(parent, group_numbers[root]))
        indicator = _box_number(terminal.containers)
        source = _BoxSource(
            box=indicator or MISSING_BOX_SENTINEL,
            container_type=_container_type(terminal),
            series=ancestor_values[0] if ancestors else "",
            placeholder_box=indicator is None,
        )
        box_sources.append(source)
        bundle.folders.extend(_folder_rows(terminal, collection, call_number, ancestor_values, source, group_numbers[root]))

    bundle.folders.sort(key=_sort_key)
    bundle.stated_scheme = stated_scheme(bundle.folders)
    bundle.numbering = bundle.stated_scheme or numbering_preference or "per-box"
    stated = {id(row) for row in bundle.folders if row.folder}
    apply_numbering(bundle.folders, bundle.numbering, first_folder)
    bundle.folders.sort(key=_sort_key)
    bundle.folders = _one_label_per_folder(bundle.folders)
    if parent_folders:
        # Check the final whole collection before selecting boxes, series or label types.
        # A placeholder numbered 10001 cannot stand for a real box numbered 10001.
        covered = {(box_key(row.box), row.folder) for row in bundle.folders if not row.placeholder_box}
        bundle.parent_folders_to_review = [
            item for item in parent_folders if (item.box, item.folder) not in covered
        ]
    bundle.stated_folders = sum(id(row) in stated for row in bundle.folders)
    bundle.boxes = _build_boxes(
        box_sources,
        bundle.folders,
        repository=repository,
        collection=collection,
        call_number=call_number,
        through_collection=bundle.numbering == "through-collection",
    )
    bundle.ancestor_columns = max((len(row.ancestors) for row in bundle.folders), default=1) or 1
    bundle.series_columns = max((len(box.all_series) for box in bundle.boxes), default=1) or 1

    return bundle


def box_key(raw: str) -> str:
    """A box number as box labels show it, without a leading "Box "."""
    return str(raw or "").replace("Box ", "").strip()


def _parent_folders(parent: YcarComponent, aggregate: int) -> Iterator[ParentFolder]:
    """Use explicit box and folder pairs only. Never infer a location from an extent."""
    # A typed volume or item in a spreadsheet is not an explicit box or folder.
    containers = [c for c in parent.containers if not c.declared_kind or c.declared_kind == c.kind]
    boxes = [c for c in containers if c.kind == "box"]
    if not boxes:
        return
    for container in containers:
        if container.kind != "folder":
            continue
        number = _normalize_declared_folder(container.indicator)
        if not re.fullmatch(r"[0-9]+[A-Za-z]*", number):
            continue
        # Respect explicit EAD links. A sheet or unlinked EAD needs a unique box.
        matches = boxes
        if container.parent_id:
            matches = [box for box in boxes if box.container_id == container.parent_id]
        if len(matches) == 1 and (box := box_key(matches[0].indicator)):
            yield ParentFolder(box, number, aggregate, len(parent.children))


def _build_boxes(
    sources: list[_BoxSource],
    folders: list[FolderLRR],
    *,
    repository: str,
    collection: str,
    call_number: str,
    through_collection: bool,
) -> list[BoxLRR]:
    """One BoxLRR per box, in shelf order, summarising that box's folder rows."""
    # Group once so each box reads only its own rows, however many boxes there are.
    sources_by_box: dict[tuple[str, bool], list[_BoxSource]] = {}
    for source in sorted(sources, key=lambda source: _natural(source.box)):
        sources_by_box.setdefault((box_key(source.box), source.placeholder_box), []).append(source)
    folders_by_box: dict[tuple[str, bool], list[FolderLRR]] = {}
    for row in folders:
        folders_by_box.setdefault((box_key(row.box), row.placeholder_box), []).append(row)

    boxes: list[BoxLRR] = []
    for key, source_rows in sources_by_box.items():
        rows = folders_by_box.get(key, [])
        first, last = _folder_span(rows) if through_collection else (None, None)
        series = [row.series for row in rows if row.series] or [s.series for s in source_rows if s.series]
        boxes.append(
            BoxLRR(
                repository=repository,
                collection=collection,
                call_number=call_number,
                box=key[0],
                placeholder_box=key[1],
                folder_count=_folder_count_text(len(rows)),
                folder_numbers=tuple(row.folder for row in rows if row.folder),
                first_folder=first,
                last_folder=last,
                container_type=source_rows[0].container_type,
                all_series=list(dict.fromkeys(series)),
            )
        )
    return boxes


def _folder_count_text(count: int) -> Optional[str]:
    if not count:
        return None
    if count == 1:
        return say("labels.folder_count_one", count=count)
    return say("labels.folder_count_many", count=count)


def _folder_span(rows: list[FolderLRR]) -> tuple[Optional[str], Optional[str]]:
    """Lowest and highest folder number in a box, or none when any number lacks leading digits.

    A number such as 2A counts by its digits, so a box holding 1, 2, 2A and 3 reads
    "Folders 1-3". The highest is left out when it equals the lowest, so a one-folder
    box reads "Folder 4", not "Folders 4-4".
    """
    leading = [re.match(r"\d+", str(row.folder or "").strip()) for row in rows]
    if not leading or not all(leading):
        return None, None
    numbers = [int(match.group()) for match in leading]
    low, high = min(numbers), max(numbers)
    return str(low), str(high) if high != low else None


def _natural(raw) -> tuple:
    """Order "2" before "10", and "2" before "2A", rather than interleaving them.

    Folder and box numbers are sometimes alphanumeric, such as 2A. It isn't regular
    practice, but it's common enough that I accounted for it in my earlier code: a 2A is
    usually an afterthought, added after a collection was first numbered with plain
    numbers, so it sorts right after 2.
    """
    text = str(raw or "").strip()
    match = re.search(r"\d+", text)
    return (int(match.group()) if match else 0, text.lower())


def _one_label_per_folder(rows: list[FolderLRR]) -> list[FolderLRR]:
    """Collapse rows that name the same folder in the same box.

    Two components can share one physical folder (a sheet or EAD export stating
    the same folder twice). A folder takes one label, so the first row in shelf
    order stands for it.
    """
    seen: dict[tuple[str, bool, str], FolderLRR] = {}
    kept: list[FolderLRR] = []
    for row in rows:
        key = (box_key(row.box), row.placeholder_box, str(row.folder or "").strip())
        if key[2] and key in seen:
            seen[key].aggregate_numbers.update(row.aggregate_numbers)
            continue
        seen[key] = row
        kept.append(row)
    return kept


def _box_number(containers: list[Container]) -> Optional[str]:
    """Return a source indicator, leaving placeholder assignment to the caller.

    In my older implementation of the label generator, I used "10001" to flag when the
    logic of the program @extract_box_number couldn't assign a box number to a
    component, no matter if it is because of the component hierarchy or the limits of
    my logic. This flag has been retained for the current implementation too to tell a
    user to verify before printing labels for boxes.
    """
    for c in containers:
        if c.kind == "box" and c.indicator:
            return c.indicator
    for c in containers:
        if c.kind != "folder" and c.indicator:
            return c.indicator
    return None


def _folder_date(comp: YcarComponent) -> str:
    if comp.dates:
        return comp.dates[0].display
    return say("labels.date_unavailable")


def _infer_folder_count(comp: YcarComponent) -> Optional[int]:
    """A folder count stated in an extent, such as "3 folders"; other units are not folders.

    My old label generator took the first whole number from any extent as the folder
    count, so "3 boxes" made three folders and "0.25 linear feet" made 25. Only an extent
    stated in folders counts now, and anything else gives one folder.
    """
    for ext in comp.extents:
        if ext.quantity and ext.quantity.isdigit() and "folder" in (ext.unit or "").lower() and int(ext.quantity) > 0:
            return int(ext.quantity)
        match = re.search(r"(?<![\d.])(\d+)\s+folders?\b", ext.display or "", re.IGNORECASE)
        if match and int(match.group(1)) > 0:
            return int(match.group(1))
    return None


def _folder_rows(
    terminal: YcarComponent,
    collection: str,
    call_number: str,
    ancestor_values: list[str],
    source: _BoxSource,
    group_number: int,
) -> list[FolderLRR]:
    """One row per physical folder the component names or counts.

    A stated folder or range gives the folder numbers; otherwise the extent gives
    only a count and the numbers are assigned later. When one component spans
    several folders, each title says which part it is ("Letters [2 of 5]").
    """
    declared = next((c for c in terminal.containers if c.kind == "folder"), None)
    if declared:
        folders: list[Optional[str]] = _declared_folders(declared.indicator.strip())
    else:
        folders = [None] * (_infer_folder_count(terminal) or 1)

    title = terminal.title_display()
    return [
        FolderLRR(
            collection=collection,
            call_number=call_number,
            box=source.box,
            placeholder_box=source.placeholder_box,
            aggregate_numbers={group_number},
            folder=folder,
            container_type=source.container_type,
            ancestors=ancestor_values,
            folder_title=title
            if len(folders) == 1
            else say("labels.folder_part", title=title, number=n, total=len(folders)),
            folder_dates=_folder_date(terminal),
        )
        for n, folder in enumerate(folders, 1)
    ]


def _declared_folders(text: str) -> list[str]:
    """Folder numbers named by a stated folder: "4" is one, "2-6" is five.

    A range that runs backwards is not expanded; it is kept as written so the
    mistake stays visible on the label rather than being silently reordered.
    """
    match = re.fullmatch(r"(?:folder\s*)?(\d+)\s*-\s*(?:folder\s*)?(\d+)", text, flags=re.IGNORECASE)
    if match:
        first, last = (int(n) for n in match.groups())
        if last >= first:
            return [str(n) for n in range(first, last + 1)]
    return [text]


def _roman(n: int) -> str:
    """A whole number in Roman numerals: 4 is IV, 41 is XLI."""
    numerals = ""
    for value, numeral in (
        (1000, "M"), (900, "CM"), (500, "D"), (400, "CD"), (100, "C"), (90, "XC"),
        (50, "L"), (40, "XL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I"),
    ):
        count, n = divmod(n, value)
        numerals += numeral * count
    return numerals


def _project_ancestors(ancestors: list[YcarComponent]) -> list[str]:
    """Ancestor titles, outermost first, with each series written as "Series {N}. Title".

    The best way to tell confidently that an archival object is a series is
    @level="series", or the level type "series" in a spreadsheet. "Series {N}." is a
    Beinecke labeling practice: ArchivesSpace exports the number and the title
    separately (for example, unitid "1" and title "Correspondence"), and the labels join
    them. N becomes a Roman numeral when the unitid is a whole number and stays as
    written otherwise. If a title already starts with "Series", we print it as is, so no
    label reads "Series Series 1". Other aggregates, such as subseries, print their
    titles as exported.

    In this tool's previous version, I treated every top-level component with a unitid
    as a series and set @level aside, because I wanted users to be able to print labels
    for any aggregate. Here, @level decides only whether a component is a series. I've suspended
    that earlier approach; for how I reach all the terminal (leaf) components, see
    YcarRecord.terminal_components.
    """
    return [_ancestor_title(ancestor) for ancestor in ancestors]


def _ancestor_title(component: YcarComponent) -> str:
    """One ancestor's title as a label prints it."""
    title = component.title_display()
    # A title that opens with "Series 1" or "Series IV" already includes its number; one
    # such as "Series of lectures" still receives the prefix.
    numbered = re.match(r"series\s+([0-9]+|[ivxlcdm]+)\b", title, flags=re.IGNORECASE)
    if (component.level or "").lower() != "series" or not component.unitid or numbered:
        return title
    number = re.sub(r"^series\s+", "", component.unitid.strip(), flags=re.IGNORECASE)
    if number.isdigit() and int(number) > 0:
        number = _roman(int(number))
    lead = say("labels.series", number=number)
    return f"{lead}{' ' if lead.endswith('.') else '. '}{title}"


def _container_type(component: YcarComponent) -> Optional[str]:
    """The container type of a component's first container, if it has any."""
    return component.containers[0].type if component.containers else None


def _sort_key(row: FolderLRR) -> tuple:
    return (*_natural(row.box), *_natural(row.folder))
