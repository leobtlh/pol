import httpx
from mcp.client import Client

from pol.mcp_server import make_server

TASK = {"id": 3, "titre": "Paiement", "agent": "claude", "etat": "a_valider", "projet": "/home/moi/projet-x"}


def fake_api(request: httpx.Request) -> httpx.Response:
    route = (request.method, request.url.path)
    if route == ("POST", "/taches"):
        if b"nulle-part" in request.content:
            return httpx.Response(404, json={"detail": "projet introuvable : nulle-part"})
        return httpx.Response(201, json=TASK)
    if route == ("GET", "/taches"):
        return httpx.Response(200, json=[TASK])
    if route == ("GET", "/taches/3"):
        return httpx.Response(200, json={**TASK, "messages": [{"texte": "Je peux pousser ?"}]})
    if route == ("POST", "/connexions/demande"):
        if b"fax" in request.content:
            return httpx.Response(422, json={"detail": "service inconnu : fax"})
        return httpx.Response(204)
    if route == ("GET", "/fichiers"):
        found = ["/home/moi/projet-x"] if request.url.params["q"] == "projet" else []
        return httpx.Response(200, json=found)
    raise httpx.ConnectError("hors ligne")


def server(handler=fake_api):
    return make_server(httpx.Client(transport=httpx.MockTransport(handler), base_url="http://pol"))


async def call(tool, args, handler=fake_api):
    async with Client(server(handler)) as client:
        result = await client.call_tool(tool, args)
    return result.is_error, result.content[0].text


async def test_confier_tache_reports_the_started_task():
    assert await call("confier_tache", {"projet": "projet-x", "titre": "Paiement", "consigne": "Code-le."}) == (
        False, "Tâche 3 lancée dans /home/moi/projet-x.")


async def test_confier_tache_surfaces_the_server_refusal():
    error, text = await call("confier_tache", {"projet": "nulle-part", "titre": "t", "consigne": "c"})
    assert error and "projet introuvable" in text


async def test_etat_taches_summarises_the_last_message():
    error, text = await call("etat_taches", {})
    assert not error and '"dernier_message": "Je peux pousser ?"' in text


async def test_etat_taches_when_empty():
    def empty(request):
        return httpx.Response(200, json=[])
    assert await call("etat_taches", {}, empty) == (False, "Aucune tâche.")


async def test_chercher_fichiers():
    assert await call("chercher_fichiers", {"requete": "projet"}) == (False, "/home/moi/projet-x")
    assert await call("chercher_fichiers", {"requete": "rien"}) == (False, "Rien trouvé.")


async def test_server_down_is_a_tool_error():
    def down(request):
        raise httpx.ConnectError("refusé")
    error, text = await call("chercher_fichiers", {"requete": "x"}, down)
    assert error and "ne répond pas" in text


async def test_connexion_requise_shows_the_button_or_reports_unknown_services():
    assert await call("connexion_requise", {"service": "gmail"}) == (False, "Le bouton de connexion est affiché dans l'app.")
    error, text = await call("connexion_requise", {"service": "fax"})
    assert error and "service inconnu" in text
