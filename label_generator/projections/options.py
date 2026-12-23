"""Presentation choices every output projection (Word, HTML, Excel) accepts."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Literal

from ..cli_core.models.lrr import BoxFolderText
from ..cli_core.projections.options import BoxKindChoice, FolderLayout

BoxFormat = Literal["default", "half-hollinger", "flat"]
BoxFormatChoice = Literal["auto", "default", "half-hollinger", "flat"]  # "auto" routes box by box


@dataclass(frozen=True)
class RenderOptions:
    """The choices a user makes about how labels are laid out; every surface passes one of these."""
    folder_layout: FolderLayout = "regular"
    box_format: BoxFormatChoice = "auto"
    box_folder_text: BoxFolderText = "omit"


def cli_box_kind(choice: BoxFormatChoice) -> BoxKindChoice:
    """Translate the desktop name for standard boxes to the CLI stock name."""
    return "full" if choice == "default" else choice


DEFAULT_RENDER_OPTIONS = RenderOptions()
