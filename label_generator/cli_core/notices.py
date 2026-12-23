"""Notices tell users what they need to know about a file: an error stops the program's run, and noteworthy information that wouldn't stop the run, but a user must know.

Every notice has a number and a name, such as 302 (missing-box). The number part follows the pattern:

- 1NN: noteworthy information occurring during the stage of opening the file
- 2NN: noteworthy information occurring during the stage of reading the file, and
- 3NN: noteworthy information occurring during the stage of making the label.

The name simply says what happened, and its wording lives in ``config/content.toml``. In this TOML file under ``notices.<name>``, you will find information about what happened and what to do, so that end users and maintainers can act on it.

Developer Rule of thumb for adding a notice: stop the run only when no useful label could come out; otherwise add a note and go on.

I replaced the earlier ``VAL-<stage>-<number>`` codes because they read as if every
problem and error were about validation.
"""

from __future__ import annotations

from dataclasses import dataclass

from label_generator.cli_core.content import content, say
from label_generator.cli_core.models.lrr import LrrBundle, MISSING_BOX_SENTINEL
from label_generator.cli_core.models.ycar import YcarRecord


@dataclass(frozen=True)
class Notice:
    """One notice and its parts: number, name, what happened, and what to do."""

    number: int
    name: str
    kind: str  # "error" stops the run, "note" comes with the labels
    title: str
    text: str
    fix: str

    @property
    def heading(self) -> str:
        kind = say("notice.error") if self.kind == "error" else say("notice.note")
        return say("notice.heading", kind=kind, number=self.number, title=self.title)

    def __str__(self) -> str:
        return "\n\n".join(part for part in (self.heading, self.text, self.fix) if part)


def notice(which: str, /, *, variant: str | None = None, **values: object) -> Notice:
    """The notice ``notices.<which>`` in content.toml, with its placeholders filled."""
    entry = content()["notices"][which]
    if variant:
        entry = entry | entry[variant]
    return Notice(
        number=entry["number"],
        name=which,
        kind=entry["kind"],
        title=entry["title"],
        text=entry["text"].format(**values),
        fix=entry["fix"].format(**values),
    )


class InputError(Exception):
    """An error notice about the input, which stops the run."""

    def __init__(self, which: str, /, *, change_settings: bool = False, **values: object):
        self.change_settings = change_settings
        self.notice = notice(which, **values)
        super().__init__(str(self.notice))


def _parent_locations(bundle: LrrBundle) -> str:
    """List each location once. Give the child count when it refers to one parent."""
    grouped: dict[str, dict[str, int | None]] = {}
    for item in bundle.parent_folders_to_review:
        folders = grouped.setdefault(item.box, {})
        folders[item.folder] = item.child_count if item.folder not in folders else None

    locations = []
    for box, folders in grouped.items():
        if len(folders) > 1:
            locations.append(say("parent_review.several", box=box, folders=", ".join(folders)))
            continue
        folder, count = next(iter(folders.items()))
        location = say("parent_review.single", box=box, folder=folder)
        if count == 1:
            location = say("parent_review.one_child", location=location)
        elif count is not None:
            location = say("parent_review.children", location=location, count=count)
        locations.append(location)
    return " · ".join(locations)


def label_notes(record: YcarRecord, bundle: LrrBundle) -> list[Notice]:
    """Notes to show with the labels actually generated for this selection."""
    notes: list[Notice] = []
    if any(row.placeholder_box for row in [*bundle.folders, *bundle.boxes]):
        notes.append(notice("missing-box", sentinel=MISSING_BOX_SENTINEL))
    if bundle.parent_folders_to_review:
        notes.append(notice("parent-folder", locations=_parent_locations(bundle)))
    if record.identity_missing():
        variant = None
        if record.title_provenance != "absent":
            variant = "call_number"
        elif record.call_number_provenance != "absent":
            variant = "collection"
        notes.append(notice("missing-identity", variant=variant))
    if bundle.boxes and record.repository is None:
        notes.append(notice("no-repository"))
    if record.replaced_characters:
        replaced = record.replaced_characters
        lines = list(dict.fromkeys(str(line) for line, _ in replaced))
        line_text = ", ".join(lines)
        if len(lines) > 1:
            line_text = (", ".join(lines[:-1]) + (", and " if len(lines) > 2 else " and ") + lines[-1])
        subject = say("replacement.one_subject") if len(replaced) == 1 else say("replacement.many_subject")
        location = say("replacement.one_line" if len(lines) == 1 else "replacement.multiple_lines", subject=subject, lines=line_text)
        notes.append(
            notice(
                "replaced-characters",
                count=len(replaced),
                characters=", ".join(dict.fromkeys(f"U+{ord(ch):04X}" for _, ch in replaced)),
                character_word=say("replacement.singular") if len(replaced) == 1 else say("replacement.plural"),
                location=location,
            )
        )

    return notes
