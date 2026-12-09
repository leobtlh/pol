"""Outils de Pol exposés à Hermes par MCP (stdio).

Hermes lance ce processus ; chaque outil appelle l'API du serveur de Pol, qui
tient les tâches, la règle d'autonomie et l'accès aux fichiers de l'utilisateur.
"""

import json
import os

import httpx
from mcp.server import MCPServer
from mcp.server.mcpserver.exceptions import ToolError


def make_server(api: httpx.Client) -> MCPServer:
    server = MCPServer("pol")

    def call(method: str, path: str, **kwargs) -> httpx.Response:
        try:
            return api.request(method, path, **kwargs)
        except httpx.HTTPError as exc:
            raise ToolError(f"Le serveur de Pol ne répond pas : {exc}") from exc

    def detail(response: httpx.Response) -> str:
        return response.json().get("detail", response.text)

    @server.tool()
    def confier_tache(projet: str, titre: str, consigne: str, agent: str = "claude") -> str:
        """Confie un travail à un agent de code sur l'ordinateur de l'utilisateur (agent « claude »
        = Claude Code). Le travail continue en arrière-plan ; l'avancement apparaît dans l'onglet
        Tâches de l'app. `projet` : nom du dossier du projet ou chemin absolu. `consigne` : la
        demande complète, telle que l'agent doit la lire."""
        body = {"agent": agent, "projet": projet, "titre": titre, "consigne": consigne}
        response = call("POST", "/taches", json=body)
        if response.status_code != 201:
            raise ToolError(detail(response))
        task = response.json()
        return f"Tâche {task['id']} lancée dans {task['projet']}."

    @server.tool()
    def etat_taches() -> str:
        """Liste les tâches confiées aux agents : état et dernier message de chaque fil."""
        summary = []
        for task in call("GET", "/taches").json()[:10]:
            messages = call("GET", f"/taches/{task['id']}").json()["messages"]
            last = messages[-1]["texte"][-1500:] if messages else ""
            summary.append({k: task[k] for k in ("id", "titre", "agent", "etat")} | {"dernier_message": last})
        return json.dumps(summary, ensure_ascii=False) if summary else "Aucune tâche."

    @server.tool()
    def connexion_requise(service: str) -> str:
        """À appeler dès que l'utilisateur demande une chose qui passe par un service que tu n'as
        pas encore (mails, agenda, Google Drive, Microsoft 365, Telegram), au lieu d'essayer.
        `service` : gmail, googlecalendar, googledrive, microsoft ou telegram. L'app affiche
        alors le bouton pour le connecter ; dis à l'utilisateur en une phrase que tu n'y es pas
        encore connecté et que le bouton est là."""
        response = call("POST", "/connexions/demande", json={"service": service})
        if response.status_code != 204:
            raise ToolError(detail(response))
        return "Le bouton de connexion est affiché dans l'app."

    @server.tool()
    def chercher_fichiers(requete: str) -> str:
        """Cherche des fichiers ou dossiers par mots du nom sur l'ordinateur de l'utilisateur."""
        return "\n".join(call("GET", "/fichiers", params={"q": requete}).json()) or "Rien trouvé."

    return server


def main() -> None:  # pragma: no cover - point d'entrée lancé par Hermes
    api = httpx.Client(base_url=os.environ.get("POL_API", "http://127.0.0.1:8000"), timeout=30)
    make_server(api).run()


if __name__ == "__main__":  # pragma: no cover
    main()
