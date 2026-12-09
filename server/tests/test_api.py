import httpx
import pytest
from fastapi.testclient import TestClient

from conftest import PUSH, REPORT, ok
from pol import store as st
from pol.api import create_app, default_db
from pol.hermes import HermesError


class EchoBrain:
    def __init__(self, ready=True, fail=False):
        self._ready, self.fail, self.calls = ready, fail, []

    def ready(self):
        return self._ready

    async def ask(self, text, conversation=None, instructions=None):
        self.calls.append((text, conversation))
        self.instructions = instructions
        if self.fail:
            raise HermesError("Hermes n'a pas répondu : délai dépassé")
        return f"Tu as dit : {text}"


@pytest.fixture
def setup(store, make_orchestrator, tmp_path):
    (tmp_path / "Documents" / "projet-x").mkdir(parents=True)
    o, agent, _ = make_orchestrator([ok("Je peux pousser ?"), ok("Poussé.")], [PUSH, REPORT])
    app = create_app(store, o, EchoBrain(), bases=lambda: [tmp_path / "Documents"])
    return TestClient(app), o, agent


def test_state_and_talk_go_through_the_call_conversation(store, make_orchestrator):
    o, _, _ = make_orchestrator([], [])
    brain = EchoBrain()
    client = TestClient(create_app(store, o, brain, connectors=StubConnectors()))
    assert client.get("/etat").json()["en_ligne"] is True
    assert client.post("/parler", json={"texte": "salut", "appel": "k1"}).json() == {"reponse": "Tu as dit : salut"}
    client.post("/parler", json={"texte": "re"})
    assert brain.calls == [("salut", "appel-k1"), ("re", "appel-defaut")]
    assert brain.instructions == "Reliés : Gmail."
    history = client.get("/conversations").json()
    assert [c["id"] for c in history] == ["defaut", "k1"]
    assert history[1]["apercu"] == "salut" and history[1]["repliques"] == 2
    assert [l["texte"] for l in client.get("/conversations/k1").json()] == ["salut", "Tu as dit : salut"]
    assert client.get("/conversations/inconnue").status_code == 404


async def test_delegate_finds_the_project_and_starts_the_task(setup, tmp_path):
    client, o, agent = setup
    response = client.post("/taches", json={"projet": "projet-x", "titre": "Paiement", "consigne": "Code-le."})
    assert response.status_code == 201
    assert response.json()["projet"] == str(tmp_path / "Documents" / "projet-x")
    await o.wait()
    assert agent.calls[0][0] == "Code-le."


def test_delegate_rejects_unknown_agent_or_project(setup):
    client, _, _ = setup
    task = {"titre": "t", "consigne": "c"}
    assert client.post("/taches", json={**task, "projet": "projet-x", "agent": "gpt"}).status_code == 422
    missing = client.post("/taches", json={**task, "projet": "nulle-part"})
    assert missing.status_code == 404 and "nulle-part" in missing.json()["detail"]


def test_search_files(setup, tmp_path):
    client, _, _ = setup
    assert client.get("/fichiers", params={"q": "projet"}).json() == [str(tmp_path / "Documents" / "projet-x")]


def test_settings_roundtrip_and_validation(setup):
    client, _, _ = setup
    assert client.get("/reglages").json() == {"autonomie": "evident", "voix": "aurore"}
    assert client.put("/reglages", json={"autonomie": "toujours"}).json() == {"autonomie": "toujours", "voix": "aurore"}
    assert client.get("/reglages").json() == {"autonomie": "toujours", "voix": "aurore"}
    assert client.put("/reglages", json={"autonomie": "parfois"}).status_code == 422


def test_voice_setting_changes_only_the_voice(setup):
    client, _, _ = setup
    assert client.put("/reglages", json={"voix": "oceane"}).json() == {"autonomie": "evident", "voix": "oceane"}
    assert client.get("/reglages").json()["voix"] == "oceane"
    assert client.put("/reglages", json={"voix": "inconnue"}).status_code == 422
    assert client.get("/reglages").json()["voix"] == "oceane"


def test_unknown_task_is_404(setup):
    client, _, _ = setup
    assert client.get("/taches/42").status_code == 404
    assert client.post("/taches/42/repondre", json={"texte": "x"}).status_code == 404


async def test_task_flow_through_the_api(setup, store):
    _, o, agent = setup
    transport = httpx.ASGITransport(app=create_app(store, o, EchoBrain()))
    async with httpx.AsyncClient(transport=transport, base_url="http://pol") as client:
        await _flow(client, o, agent)


async def _flow(client, o, agent):
    task_id = o.delegate("claude", "/tmp/x", "Paiement", "Code le paiement.")
    await o.wait()
    listed = (await client.get("/taches")).json()
    assert listed[0]["titre"] == "Paiement" and listed[0]["agent_nom"] == "Claude Code"
    detail = (await client.get(f"/taches/{task_id}")).json()
    assert detail["etat"] == st.WAITING
    assert detail["session"] == "s-1"
    assert [m["auteur"] for m in detail["messages"]] == ["pol", "agent"]
    after = (await client.post(f"/taches/{task_id}/repondre", json={"texte": "Oui", "autoriser": True})).json()
    assert after["etat"] == st.RUNNING
    await o.wait()
    assert agent.calls[-1] == ("Oui", "s-1", True)
    assert (await client.get(f"/taches/{task_id}")).json()["etat"] == st.DONE


def test_default_db_location(tmp_path, monkeypatch):
    monkeypatch.setenv("POL_DB", str(tmp_path / "a" / "pol.db"))
    assert default_db() == str(tmp_path / "a" / "pol.db")
    assert (tmp_path / "a").is_dir()


def test_talk_without_hermes_explains_how_to_fix(store, make_orchestrator):
    o, _, _ = make_orchestrator([], [])
    client = TestClient(create_app(store, o, EchoBrain(ready=False)))
    assert client.get("/etat").json()["modele"] is False
    response = client.post("/parler", json={"texte": "salut"})
    assert response.status_code == 503 and "HERMES_API_KEY" in response.json()["detail"]


def test_talk_when_hermes_fails_is_a_502(store, make_orchestrator):
    o, _, _ = make_orchestrator([], [])
    client = TestClient(create_app(store, o, EchoBrain(fail=True), connectors=StubConnectors()))
    response = client.post("/parler", json={"texte": "salut"})
    assert response.status_code == 502 and "délai" in response.json()["detail"]


def test_call_needs_livekit_then_returns_a_room(store, make_orchestrator, monkeypatch):
    o, _, _ = make_orchestrator([], [])
    client = TestClient(create_app(store, o, EchoBrain()))
    monkeypatch.delenv("LIVEKIT_URL", raising=False)
    assert client.post("/appel").status_code == 503
    monkeypatch.setenv("LIVEKIT_URL", "ws://localhost:7880")
    monkeypatch.setenv("LIVEKIT_API_KEY", "devkey")
    monkeypatch.setenv("LIVEKIT_API_SECRET", "secret-de-test-assez-long-pour-hs256")
    call = client.post("/appel").json()
    assert call["url"] == "ws://localhost:7880" and call["salle"].startswith("appel-") and call["jeton"]
    via_tailscale = {"x-forwarded-proto": "https", "x-forwarded-host": "pc.tail.ts.net"}
    assert client.post("/appel", headers=via_tailscale).json()["url"] == "wss://pc.tail.ts.net/livekit"


def test_serves_the_web_app_next_to_the_api(store, make_orchestrator, tmp_path):
    o, _, _ = make_orchestrator([], [])
    (tmp_path / "index.html").write_text("<p>Pol</p>")
    client = TestClient(create_app(store, o, EchoBrain(), web_app=tmp_path))
    assert client.get("/").text == "<p>Pol</p>"
    assert client.get("/etat").json()["en_ligne"] is True
    bare = TestClient(create_app(store, o, EchoBrain(), web_app=tmp_path / "absent"))
    assert bare.get("/").status_code == 404


class StubConnectors:
    def __init__(self):
        from pol.connectors import Connectors

        self.real = Connectors(clock=lambda: 0.0)
        self.fail = False

    async def listing(self):
        return [{"id": "gmail", "nom": "Gmail", "connecte": False, "disponible": True}]

    async def connect(self, service):
        from pol.connectors import ConnectorError

        if self.fail:
            raise ConnectorError("Sign in with `hermes login` first.")
        return f"https://portal.example/{service}"

    def request(self, service):
        self.real.request(service)

    def clear(self):
        self.real.clear()

    def pending(self):
        return self.real.pending()

    def forget(self):
        self.forgotten = True

    async def briefing(self):
        return "Reliés : Gmail."


def test_connections_request_connect_and_dismiss(store, make_orchestrator):
    o, _, _ = make_orchestrator([], [])
    stub = StubConnectors()
    client = TestClient(create_app(store, o, EchoBrain(), connectors=stub))
    assert client.get("/connexions").json()[0]["id"] == "gmail"
    assert client.get("/etat").json()["connexion_demandee"] is None
    assert client.post("/connexions/demande", json={"service": "fax"}).status_code == 422
    assert client.post("/connexions/demande", json={"service": "gmail"}).status_code == 204
    assert client.get("/etat").json()["connexion_demandee"]["nom"] == "Gmail"
    assert client.post("/connexions/gmail/connecter").json() == {"url": "https://portal.example/gmail"}
    assert client.get("/etat").json()["connexion_demandee"] is None
    client.post("/connexions/demande", json={"service": "gmail"})
    assert client.delete("/connexions/demande").status_code == 204
    assert client.get("/etat").json()["connexion_demandee"] is None
    stub.fail = True
    failed = client.post("/connexions/gmail/connecter")
    assert failed.status_code == 502 and "hermes login" in failed.json()["detail"]
