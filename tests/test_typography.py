"""The live proof and Word sheets take every stock's type from the shared CLI settings."""

from pathlib import Path

import pytest

from label_generator.cli_core.projections import typography as cli_type
from label_generator.projections import typography as proof_type
from label_generator.projections.html import render_box_html, render_folder_html
from label_generator.projections.options import RenderOptions
from label_generator.projections.word import render_box_docx, render_folder_docx
from label_generator.pipeline import analyze


@pytest.fixture
def bundle():
    return analyze(Path(__file__).parent / "fixtures/rosina-native.csv").bundle


@pytest.mark.parametrize("stock,section,sheet,vertical", [
    ("folder", "folder", None, False),
    ("default", "box.full", "avery-5164", False),
    ("half-hollinger", "box.half-hollinger", "avery-5163", True),
    ("flat", "box.flat", "avery-5163", False),
])
def test_stock_typography_reaches_word_and_html(bundle, stock, section, sheet, vertical, tmp_path, monkeypatch):
    settings = tmp_path / "typography.toml"
    sections = ("folder", "box.full", "box.half-hollinger", "box.flat")
    settings.write_text("\n".join(
        f'[{name}]\nfont = "Test Face {n}"\nsize = {11.5 + n}' for n, name in enumerate(sections)
    ))
    monkeypatch.setattr(cli_type, "CONFIG_FILE", settings)
    cli_type.typography.cache_clear()
    try:
        if stock == "folder":
            document = render_folder_docx(bundle)
            html = render_folder_html(bundle)
        else:
            document = render_box_docx(bundle.boxes, sheet=sheet, vertical=vertical)
            html = render_box_html(bundle, options=RenderOptions(box_format=stock))
        index = sections.index(section)
        face, size = f"Test Face {index}", 11.5 + index
        runs = [run for table in document.tables for row in table.rows for cell in row.cells
                for para in cell.paragraphs for run in para.runs if run.text]
        assert {(run.font.name, run.font.size.pt) for run in runs} == {(face, size)}
        # CSS whitespace differs between the page rule and a stock-specific style.
        assert f"font-family:{face},sans-serif;font-size:{size}pt".replace(" ", "") in html.replace(" ", "")
    finally:
        cli_type.typography.cache_clear()


def test_proof_padding_and_cut_guide_come_from_config(bundle, tmp_path: Path, monkeypatch):
    config = tmp_path / "proof.toml"
    config.write_text('[proof]\nlabel_padding_in = 0.37\ncut_guide = "3px dotted #123456"')
    monkeypatch.setattr(proof_type, "CONFIG_FILE", config)
    proof_type.proof_settings.cache_clear()
    try:
        html = render_folder_html(bundle)
        assert "padding: 0.37in" in html and "3px dotted #123456" in html
    finally:
        proof_type.proof_settings.cache_clear()
