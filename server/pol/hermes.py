"""Le cerveau de Pol : Hermes Agent, joint par son API compatible OpenAI.

Hermes garde la mémoire de l'utilisateur, a son propre terminal (un conteneur
Docker) et appelle les outils de Pol par MCP (voir `pol.mcp_server`).
"""

import json
import os
import re

import httpx
from pydantic import ValidationError

from .policy import Assessment

# Un tour d'Hermes peut enchaîner plusieurs appels au modèle et des commandes.
TIMEOUT = httpx.Timeout(600.0, connect=5.0)

NOT_CONFIGURED = (
    "Pol n'est pas relié à Hermes : définis HERMES_URL et HERMES_API_KEY dans server/.env "
    "(la clé est API_SERVER_KEY du profil Hermes « pol »), puis redémarre le serveur."
)

ASSESS_PROMPT = """Tu as confié une tâche à un agent de code et il vient de rendre la main. \
D'après le fil ci-dessous et ce que tu sais de l'utilisateur, réponds uniquement par un objet JSON :
{{"is_question": bool, "sensitive": bool, "answer": string ou null, "confident": bool}}
- is_question : l'agent attend une réponse ou un accord.
- sensitive : la suite engage l'utilisateur (push de code, envoi, paiement, réservation, suppression).
- answer : la réponse que tu donnerais à sa place, ou null.
- confident : cette réponse découle sans doute possible de ce que tu sais. En cas de doute, false.

Fil de la tâche :
{thread}

Dernier message de l'agent :
{last}"""

# Sans lecture fiable, Pol ne répond pas seul : il transmet à l'utilisateur.
CAUTIOUS = Assessment(is_question=True, sensitive=True)


class HermesError(Exception):
    pass


def output_text(response: dict) -> str:
    """Texte final d'une réponse `/v1/responses` (sans les commentaires intermédiaires)."""
    parts = [
        c.get("text", "")
        for item in response.get("output", [])
        if item.get("type") == "message" and item.get("phase") != "commentary"
        for c in item.get("content", [])
    ]
    return "".join(parts).strip()


def parse_assessment(text: str) -> Assessment:
    match = re.search(r"\{.*\}", text, re.DOTALL)
    if match is None:
        return CAUTIOUS
    try:
        return Assessment.model_validate_json(match.group(0))
    except ValidationError:
        return CAUTIOUS


class Hermes:
    def __init__(self, base_url: str, key: str, client: httpx.AsyncClient | None = None, model: str = "pol"):
        self.base_url = base_url.rstrip("/")
        self.key = key
        self.model = model
        self.client = client or httpx.AsyncClient(timeout=TIMEOUT)

    @classmethod
    def from_env(cls) -> "Hermes":
        return cls(os.environ.get("HERMES_URL", "http://127.0.0.1:8643"), os.environ.get("HERMES_API_KEY", ""))

    def ready(self) -> bool:
        return bool(self.key)

    async def ask(self, text: str, conversation: str | None = None, instructions: str | None = None) -> str:
        body: dict = {"model": self.model, "input": text}
        if instructions:
            body["instructions"] = instructions
        if conversation:
            body["conversation"] = conversation
        else:
            body["store"] = False
        try:
            response = await self.client.post(
                f"{self.base_url}/v1/responses", json=body, headers={"Authorization": f"Bearer {self.key}"}
            )
            response.raise_for_status()
            return output_text(response.json())
        except (httpx.HTTPError, json.JSONDecodeError) as exc:
            raise HermesError(f"Hermes n'a pas répondu : {exc}") from exc

    async def assess(self, thread: str, last_message: str) -> Assessment:
        try:
            text = await self.ask(ASSESS_PROMPT.format(thread=thread, last=last_message))
        except HermesError:
            return CAUTIOUS
        return parse_assessment(text)
