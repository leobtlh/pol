"""API HTTP consommée par l'app (mobile et PC)."""

import os
import socket
import uuid
from pathlib import Path

from fastapi import APIRouter, FastAPI, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel

from . import files
from .connectors import SERVICES, SOON, ConnectorError, Connectors
from . import store as st
from .agents import AGENTS
from .hermes import NOT_CONFIGURED, Hermes, HermesError
from .orchestrator import Orchestrator
from .policy import LEVELS
from .voice import VOICES, call_token


class Said(BaseModel):
    texte: str
    # Chaque appel est une conversation Hermes à part ; la mémoire fait le lien.
    appel: str = "defaut"


class Reply(BaseModel):
    texte: str
    autoriser: bool = False


class NewTask(BaseModel):
    agent: str = "claude"
    projet: str
    titre: str
    consigne: str


class Needed(BaseModel):
    service: str


class Settings(BaseModel):
    """Seuls les réglages envoyés changent."""

    autonomie: str | None = None
    voix: str | None = None


def livekit_url(request: Request) -> str | None:
    """Adresse LiveKit vue du client : en local, LIVEKIT_URL ; via `tailscale serve`, même hôte en wss."""
    if request.headers.get("x-forwarded-proto") == "https":
        return f"wss://{request.headers.get('x-forwarded-host', request.url.hostname)}/livekit"
    return os.environ.get("LIVEKIT_URL")


def task_summary(task: st.Task) -> dict:
    agent = AGENTS.get(task.agent)
    return {
        "id": task.id,
        "titre": task.title,
        "agent": task.agent,
        "agent_nom": agent.label if agent else task.agent,
        "projet": task.project_dir,
        "etat": task.status,
        "session": task.session_id,
        "creee": task.created_at,
        "maj": task.updated_at,
    }


def task_detail(task: st.Task) -> dict:
    messages = [{"id": m.id, "auteur": m.author, "texte": m.text, "auto": m.auto, "date": m.created_at}
                for m in task.messages]
    return {**task_summary(task), "reponses_auto": sum(m.auto for m in task.messages), "messages": messages}


WEB_APP = Path(__file__).resolve().parents[2] / "app" / "build" / "web"


def create_app(
    store: st.Store,
    orchestrator: Orchestrator,
    brain: Hermes,
    bases=files.roots,
    web_app: Path | None = None,
    connectors: Connectors | None = None,
) -> FastAPI:
    connectors = connectors or Connectors()
    app = FastAPI(title="Pol")
    app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])
    app.include_router(conversation_routes(store, brain, connectors))
    app.include_router(connection_routes(connectors))
    app.include_router(task_routes(store, orchestrator, bases))
    app.include_router(settings_routes(store))
    if web_app is not None and (web_app / "index.html").is_file():
        # L'app web est servie à la même adresse que l'API (monté en dernier : les routes passent avant).
        app.mount("/", StaticFiles(directory=web_app, html=True), name="app")
    return app


def conversation_routes(store: st.Store, brain: Hermes, connectors: Connectors) -> APIRouter:
    router = APIRouter()

    @router.get("/etat")
    def state():
        return {"en_ligne": True, "machine": socket.gethostname(), "modele": brain.ready(),
                "connexion_demandee": connectors.pending()}

    @router.post("/parler")
    async def talk(said: Said):
        if not brain.ready():
            raise HTTPException(503, NOT_CONFIGURED)
        store.record(said.appel, False, said.texte)
        try:
            briefing = await connectors.briefing()
            reply = await brain.ask(said.texte, conversation=f"appel-{said.appel}", instructions=briefing)
        except HermesError as exc:
            raise HTTPException(502, str(exc)) from exc
        store.record(said.appel, True, reply)
        return {"reponse": reply}

    @router.get("/conversations")
    def conversations():
        return [{"id": c.id, "debut": c.started_at, "fin": c.updated_at, "apercu": c.opening, "repliques": c.lines}
                for c in store.conversations()]

    @router.get("/conversations/{conversation}")
    def conversation(conversation: str):
        lines = store.conversation(conversation)
        if not lines:
            raise HTTPException(404, "conversation introuvable")
        return [{"pol": l.from_pol, "texte": l.text, "date": l.created_at} for l in lines]

    @router.post("/appel")
    def start_call(request: Request):
        """Ouvre un appel vocal : salle LiveKit neuve, où l'agent Pol est envoyé."""
        url = livekit_url(request)
        if not url or not os.environ.get("LIVEKIT_API_KEY"):
            raise HTTPException(503, "Appel vocal indisponible : LIVEKIT_URL, LIVEKIT_API_KEY et LIVEKIT_API_SECRET manquent.")
        room = f"appel-{uuid.uuid4().hex[:12]}"
        return {"url": url, "jeton": call_token(room), "salle": room}

    return router


def connection_routes(connectors: Connectors) -> APIRouter:
    router = APIRouter(prefix="/connexions")

    @router.get("")
    async def connections():
        return await connectors.listing()

    @router.post("/demande", status_code=204)
    def request_connection(body: Needed):
        """Pol signale qu'il lui manque un service : l'app affiche le bouton pour le relier."""
        if body.service not in SERVICES and body.service not in SOON:
            raise HTTPException(422, f"service inconnu : {body.service}")
        connectors.request(body.service)

    @router.delete("/demande", status_code=204)
    def dismiss_request():
        connectors.clear()

    @router.post("/{service}/connecter")
    async def connect(service: str):
        try:
            url = await connectors.connect(service)
        except ConnectorError as exc:
            raise HTTPException(502, str(exc)) from exc
        connectors.clear()
        connectors.forget()
        return {"url": url}

    return router


def task_routes(store: st.Store, orchestrator: Orchestrator, bases) -> APIRouter:
    router = APIRouter()

    def get_task(task_id: int) -> st.Task:
        task = store.task(task_id)
        if task is None:
            raise HTTPException(404, "tâche introuvable")
        return task

    @router.get("/taches")
    def tasks():
        return [task_summary(t) for t in store.tasks()]

    @router.post("/taches", status_code=201)
    async def delegate(body: NewTask):
        if body.agent not in AGENTS:
            raise HTTPException(422, f"agent inconnu : {body.agent}")
        project_dir = files.find_project(body.projet, bases())
        if project_dir is None:
            raise HTTPException(404, f"projet introuvable : {body.projet}")
        task_id = orchestrator.delegate(body.agent, str(project_dir), body.titre, body.consigne)
        return task_detail(get_task(task_id))

    @router.get("/taches/{task_id}")
    def task(task_id: int):
        return task_detail(get_task(task_id))

    @router.post("/taches/{task_id}/repondre")
    async def reply(task_id: int, body: Reply):
        get_task(task_id)
        orchestrator.reply(task_id, body.texte, allow_sensitive=body.autoriser)
        return task_detail(get_task(task_id))

    @router.get("/fichiers")
    def search(q: str):
        return [str(p) for p in files.search(q, bases())]

    return router


def settings_routes(store: st.Store) -> APIRouter:
    router = APIRouter(prefix="/reglages")

    def current() -> dict:
        return {"autonomie": store.setting("autonomy"), "voix": store.setting("voice")}

    @router.get("")
    def settings():
        return current()

    @router.put("")
    def set_settings(body: Settings):
        if body.autonomie is not None and body.autonomie not in LEVELS:
            raise HTTPException(422, f"autonomie : une valeur parmi {', '.join(LEVELS)}")
        if body.voix is not None and body.voix not in VOICES:
            raise HTTPException(422, f"voix : une valeur parmi {', '.join(VOICES)}")
        if body.autonomie is not None:
            store.set_setting("autonomy", body.autonomie)
        if body.voix is not None:
            store.set_setting("voice", body.voix)
        return current()

    return router


def default_db() -> str:
    return st.default_path()


def build() -> FastAPI:  # pragma: no cover - câblage réel, sans appel réseau en test
    store = st.Store(default_db())
    hermes = Hermes.from_env()
    return create_app(store, Orchestrator(store, AGENTS, hermes), hermes, web_app=WEB_APP)
