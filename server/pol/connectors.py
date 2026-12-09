"""Services que Pol peut atteindre (mails, agenda, fichiers en ligne).

Ils passent par les connecteurs d'Hermes (Nous Portal) : l'utilisateur relie
son compte dans le navigateur, puis Hermes a les outils du service.
"""

import asyncio
import logging
import os
import re
import time

# Services reliables aujourd'hui, avec leur nom de connecteur Hermes.
log = logging.getLogger(__name__)

SERVICES = {"gmail": "Gmail", "googlecalendar": "Google Agenda", "googledrive": "Google Drive"}
# Affichés dans les Réglages, pas encore branchés.
SOON = {"microsoft": "Microsoft 365", "telegram": "Telegram"}

URL = re.compile(r"https://\S+")
# Une demande de connexion faite par Pol reste affichée ce temps-là.
REQUEST_TTL = 600
# L'état des connexions est relu au plus une fois par minute (la commande prend ~3 s).
STATUS_TTL = 60


class ConnectorError(Exception):
    pass


def hermes_command(*args: str) -> list[str]:
    return [os.environ.get("HERMES_BIN", "hermes"), "-p", os.environ.get("HERMES_PROFILE", "pol"), *args]


def parse_status(output: str) -> dict[str, bool]:
    status = {}
    for line in output.splitlines():
        parts = line.split(None, 1)
        if len(parts) == 2 and parts[0] in SERVICES:
            status[parts[0]] = parts[1].strip().startswith("connected")
    return status


def _report_failure(task: asyncio.Task) -> None:
    if not task.cancelled() and (error := task.exception()):
        log.warning("état des connexions illisible, on garde le dernier connu : %s", error)


class Connectors:
    def __init__(self, command=hermes_command, clock=time.monotonic):
        self.command = command
        self.clock = clock
        self.requested: tuple[str, float] | None = None
        self.cached: tuple[dict[str, bool], float] | None = None
        self.refreshing: asyncio.Task | None = None

    async def _spawn(self, *args: str):
        return await asyncio.create_subprocess_exec(
            *self.command(*args), stdin=asyncio.subprocess.DEVNULL,
            stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT,
        )

    async def status(self, fresh: bool = False) -> dict[str, bool]:
        if not fresh and self.cached and self.clock() - self.cached[1] < STATUS_TTL:
            return self.cached[0]
        proc = await self._spawn("connectors", "list")
        out, _ = await proc.communicate()
        found = parse_status(out.decode())
        status = {service: found.get(service, False) for service in SERVICES}
        self.cached = (status, self.clock())
        return status

    def warm(self) -> None:
        """Relit l'état en fond (quelques secondes chez Hermes), une seule fois à la fois."""
        if self.refreshing is None or self.refreshing.done():
            self.refreshing = asyncio.create_task(self.status(fresh=True))
            self.refreshing.add_done_callback(_report_failure)

    async def known(self) -> dict[str, bool]:
        """Le dernier état connu, sans faire attendre la réponse ; relu en fond s'il a vieilli."""
        if self.cached is None:
            self.warm()
            return await asyncio.shield(self.refreshing)
        if self.clock() - self.cached[1] >= STATUS_TTL:
            self.warm()
        return self.cached[0]

    async def briefing(self) -> str:
        """Ce que Pol doit savoir de ses connexions, joint à chaque message envoyé à Hermes."""
        status = await self.known()
        linked = [SERVICES[k] for k, ok in status.items() if ok]
        missing = [SERVICES[k] for k, ok in status.items() if not ok]
        lines = ["État de tes connexions, à jour :"]
        if linked:
            lines.append(f"- Reliés : {', '.join(linked)}. Leurs outils s'appellent connectors__<service>__… : "
                         "trouve-les avec tool_search (par exemple « gmail »), puis sers-t'en sans demander.")
        if missing:
            lines.append(f"- Pas encore reliés : {', '.join(missing)}. Si on te les demande, appelle "
                         "mcp__pol__connexion_requise et dis que le bouton pour les relier est affiché.")
        lines.append(f"- Bientôt : {', '.join(SOON.values())}.")
        return "\n".join(lines)

    async def listing(self) -> list[dict]:
        status = await self.status(fresh=True)
        ready = [{"id": k, "nom": v, "connecte": status[k], "disponible": True} for k, v in SERVICES.items()]
        return ready + [{"id": k, "nom": v, "connecte": False, "disponible": False} for k, v in SOON.items()]

    async def connect(self, service: str, timeout: float = 30) -> str:
        """Lance le raccordement et rend le lien à ouvrir ; Hermes attend la validation en fond."""
        if service not in SERVICES:
            raise ConnectorError(f"{SOON.get(service, service)} n'est pas encore pris en charge.")
        proc = await self._spawn("connectors", "connect", service)
        seen = []
        try:
            async with asyncio.timeout(timeout):
                async for raw in proc.stdout:
                    line = raw.decode().strip()
                    seen.append(line)
                    if match := URL.search(line):
                        return match.group(0)
        except TimeoutError:
            proc.kill()
            raise ConnectorError("Hermes n'a pas donné de lien de connexion à temps.") from None
        raise ConnectorError(" ".join(seen)[-300:] or "Hermes n'a pas pu lancer la connexion.")

    def forget(self) -> None:
        """Oublie l'état mis en cache (après un raccordement)."""
        self.cached = None

    def request(self, service: str) -> None:
        self.requested = (service, self.clock())

    def clear(self) -> None:
        self.requested = None

    def pending(self) -> dict | None:
        if self.requested is None or self.clock() - self.requested[1] > REQUEST_TTL:
            return None
        service = self.requested[0]
        return {"id": service, "nom": SERVICES.get(service) or SOON.get(service, service),
                "disponible": service in SERVICES}
