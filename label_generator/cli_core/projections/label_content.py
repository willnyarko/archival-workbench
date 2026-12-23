"""The lines of text that make up a label, as the Word writer prints them."""

from __future__ import annotations

from textwrap import wrap

from label_generator.cli_core.content import say
from label_generator.cli_core.models.lrr import BoxLRR, FolderLRR


def box_heading(row: BoxLRR) -> str:
    """The line that names the box on its label."""
    return say("labels.box_heading", box=row.box)


def box_folder_line(row: FolderLRR) -> str:
    """The line that gives a folder label its box and folder number."""
    return say("labels.box_and_folder", box=row.box, folder=row.folder or "")


def ancestor_chain(row: FolderLRR) -> str:
    """Every ancestor below the series line, joined into one run of text."""
    return " / ".join(filter(None, row.ancestors[1:]))


def _folder_number_groups(numbers: tuple[str, ...]) -> str:
    """Join consecutive plain numbers only. Preserve gaps, suffixes and leading zeros."""
    groups = []
    start = 0
    for i, current in enumerate(numbers):
        if i + 1 < len(numbers) and current.isascii() and current.isdecimal() and not current.startswith("0"):
            if numbers[i + 1] == str(int(current) + 1):
                continue
        groups.append(current if i == start else f"{numbers[start]}–{current}")
        start = i + 1
    return ", ".join(groups)


def box_range_text(row: BoxLRR) -> str:
    """The folders a box holds, as a range, a single folder or a count."""
    if row.folder_text_mode == "range" and len(row.folder_numbers) > 1:
        return say("labels.folder_numbers", numbers=_folder_number_groups(row.folder_numbers))
    if row.first_folder and row.last_folder:
        return say("labels.folder_range", first=row.first_folder, last=row.last_folder)
    if row.first_folder:
        return say("labels.folder_single", first=row.first_folder)
    return row.folder_count or ""


BOX_LINE_PT = 11.5


def full_box_lines(row: BoxLRR, folders: str) -> list[tuple[str, str, float]]:
    """Field, text and space above it in points on a full-size label.

    The template leaves three blank lines after the repository and before
    the box, with single blanks between the other fields. Without a series,
    the box moves up one line. The optional range never moves the box.
    """
    fields = [
        ("repository", str(row.repository), 1),
        ("collection", str(row.collection), 3),
        ("call", str(row.call_number), 1),
    ]
    if row.series:
        fields.append(("series", row.series, 1))
    fields.append(("box", box_heading(row), 3 if row.series else 4))
    if folders:
        fields.append(("range", folders, 1))

    # Reserve room for a range even when hidden. Reduce whitespace first
    # for long descriptions that could wrap on a four-inch label.
    extra = sum(max(0, len(wrap(text, 42)) - 1) for _, text, _ in fields)
    blank = min(BOX_LINE_PT, max(0, (240 - (6 + extra) * BOX_LINE_PT) / 10))
    return [(key, text, count * blank) for key, text, count in fields]
