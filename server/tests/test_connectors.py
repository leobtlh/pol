import asyncio
import sys
import textwrap

import pytest

from pol.connectors import REQUEST_TTL, STATUS_TTL, ConnectorError, Connectors, hermes_command, parse_status


def fake_hermes(tmp_path, script):
    """Faux binaire `hermes` : un script Python qui écrit ce qu'on lui dicte."""
    path = tmp_path / "hermes"
    path.write_text(f"#!{sys.executable}\nimport sys, time\n" + textwrap.dedent(script))
    path.chmod(0o755)
    return lambda *args: [str(path), *args]


LISTING = """\
print("gmail                      connected (moi@example.com)")
print("googlecalendar             not connected")
print("slack                      not connected")
"""


def test_parse_status_keeps_known_services():
    assert parse_status("gmail   connected\nslack  connected\ngoogledrive  not connected") == {
        "gmail": True, "googledrive": False}


async def test_listing_marks_connected_and_upcoming_services(tmp_path):
    rows = await Connectors(fake_hermes(tmp_path, LISTING)).listing()
    by_id = {r["id"]: r for r in rows}
    assert by_id["gmail"]["connecte"] and not by_id["googledrive"]["connecte"]
    assert by_id["telegram"] == {"id": "telegram", "nom": "Telegram", "connecte": False, "disponible": False}


async def test_connect_returns_the_link_hermes_prints(tmp_path):
    script = 'print("Ouvre ce lien :", flush=True)\nprint("https://portal.example/c/abc", flush=True)\ntime.sleep(30)\n'
    assert await Connectors(fake_hermes(tmp_path, script)).connect("gmail") == "https://portal.example/c/abc"


async def test_connect_reports_hermes_errors(tmp_path):
    connectors = Connectors(fake_hermes(tmp_path, 'print("Sign in with `hermes login` first.")\n'))
    with pytest.raises(ConnectorError, match="hermes login"):
        await connectors.connect("gmail")
    with pytest.raises(ConnectorError, match="pas encore"):
        await connectors.connect("telegram")


async def test_connect_gives_up_when_no_link_comes(tmp_path):
    with pytest.raises(ConnectorError, match="à temps"):
        await Connectors(fake_hermes(tmp_path, "time.sleep(5)\n")).connect("gmail", timeout=0.3)


def test_request_is_shown_then_expires():
    now = [100.0]
    connectors = Connectors(clock=lambda: now[0])
    assert connectors.pending() is None
    connectors.request("gmail")
    assert connectors.pending() == {"id": "gmail", "nom": "Gmail", "disponible": True}
    connectors.request("telegram")
    assert connectors.pending()["disponible"] is False
    now[0] += REQUEST_TTL + 1
    assert connectors.pending() is None
    connectors.request("gmail")
    connectors.clear()
    assert connectors.pending() is None


def test_hermes_command_targets_pols_profile(monkeypatch):
    monkeypatch.delenv("HERMES_PROFILE", raising=False)
    assert hermes_command("connectors", "list")[1:] == ["-p", "pol", "connectors", "list"]


async def test_briefing_tells_pol_what_is_linked_and_reuses_the_status(tmp_path):
    now = [0.0]
    connectors = Connectors(fake_hermes(tmp_path, LISTING), clock=lambda: now[0])
    text = await connectors.briefing()
    assert "Reliés : Gmail" in text and "tool_search" in text
    assert "Pas encore reliés : Google Agenda, Google Drive" in text and "connexion_requise" in text
    connectors.command = lambda *a: ["false"]  # ne doit pas être relancé : l'état est en cache
    assert await connectors.briefing() == text
    connectors.forget()
    assert "Reliés" not in await connectors.briefing()


async def test_stale_status_answers_at_once_and_refreshes_in_the_background(tmp_path):
    now = [0.0]
    connectors = Connectors(fake_hermes(tmp_path, LISTING), clock=lambda: now[0])
    connectors.warm()  # début d'appel : l'état se charge pendant que l'on parle
    assert "Reliés : Gmail" in await connectors.briefing()
    now[0] += STATUS_TTL + 1
    connectors.command = fake_hermes(tmp_path, 'time.sleep(0.5)\nprint("gmail  not connected")\n')
    async with asyncio.timeout(0.2):  # l'ancien état sert tout de suite, sans attendre Hermes
        assert "Reliés : Gmail" in await connectors.briefing()
    await connectors.refreshing
    assert "Reliés" not in await connectors.briefing()


async def test_a_failed_refresh_keeps_the_last_known_status(tmp_path):
    now = [0.0]
    connectors = Connectors(fake_hermes(tmp_path, LISTING), clock=lambda: now[0])
    text = await connectors.briefing()
    now[0] += STATUS_TTL + 1
    connectors.command = lambda *a: ["/introuvable/hermes"]
    assert await connectors.briefing() == text
    await asyncio.sleep(0.05)
    assert connectors.refreshing.done() and await connectors.briefing() == text
