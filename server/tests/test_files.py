from pathlib import Path

from pol import files


def tree(tmp_path: Path) -> Path:
    for rel in [
        "projets/projet-x/src/app.py",
        "projets/projet-x/node_modules/projet-x/index.js",
        "archives/vieux/projet-x-copie/readme.md",
        "factures/Facture Swisscom mars.pdf",
        ".cache/facture.pdf",
    ]:
        path = tmp_path / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("")
    return tmp_path


def test_search_matches_every_word_case_insensitive(tmp_path):
    base = tree(tmp_path)
    assert [p.name for p in files.search("swisscom FACTURE", [base])] == ["Facture Swisscom mars.pdf"]


def test_search_skips_hidden_and_dependency_folders(tmp_path):
    base = tree(tmp_path)
    found = files.search("projet-x", [base])
    assert not any("node_modules" in p.parts for p in found)
    assert files.search("facture.pdf", [base]) == []


def test_search_respects_the_limit(tmp_path):
    base = tree(tmp_path)
    assert len(files.search("projet", [base], limit=1)) == 1


def test_find_project_prefers_the_shallowest_match(tmp_path):
    base = tree(tmp_path)
    assert files.find_project("projet-x", [base]) == base / "projets" / "projet-x"


def test_find_project_accepts_an_absolute_path(tmp_path):
    assert files.find_project(str(tmp_path), []) == tmp_path


def test_find_project_returns_none_when_missing(tmp_path):
    assert files.find_project("introuvable", [tree(tmp_path)]) is None


def test_roots_from_environment(tmp_path, monkeypatch):
    monkeypatch.setenv("POL_ROOTS", f"{tmp_path}:/n/existe/pas")
    assert files.roots() == [tmp_path]


def test_roots_default_to_home_folders(tmp_path, monkeypatch):
    monkeypatch.delenv("POL_ROOTS", raising=False)
    monkeypatch.setattr(Path, "home", lambda: tmp_path)
    (tmp_path / "Documents").mkdir()
    assert files.roots() == [tmp_path / "Documents"]


def test_walk_stops_after_max_entries(tmp_path, monkeypatch):
    monkeypatch.setattr(files, "MAX_ENTRIES", 2)
    for i in range(5):
        (tmp_path / f"f{i}").write_text("")
    assert len(list(files.walk(tmp_path))) == 2
