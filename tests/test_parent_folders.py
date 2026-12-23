"""The standalone Workbench carries its own label engine."""

from label_generator.pipeline import analyze, generate


def test_parent_folder_in_preview_and_saved_rows(tmp_path):
    source = tmp_path / "nested.csv"
    source.write_text("""depth,title,top_ind,child_ind
1,Letters,97,1818
2,First,,
2,Second,,
1,Other folder,97,1817
1,Other box,98,1818
""", encoding="utf-8")
    analysis = analyze(source)
    for formats in (["html"], ["word", "csv"]):
        result = generate(analysis, tmp_path, scope="boxes", choices="97", formats=formats)
        [review] = [w for w in result.warnings if w.code == "305"]
        assert "Box 97, Folder 1818" in str(review) and "2 child descriptions" in str(review)
        assert not any(w.code == "302" for w in result.warnings)
        assert [row.folder for row in result.bundle.folders] == ["1817"]
        assert all(p.is_file() for p in result.output_paths)
    other = generate(analysis, tmp_path, scope="boxes", choices="98", labels="boxes", formats=["csv"])
    assert not any(w.code == "305" for w in other.warnings)
