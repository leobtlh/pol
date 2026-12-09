"""Agents auxquels Pol confie le travail.

v1 : Claude Code, lancé en mode non interactif dans le dossier du projet. Chaque
tour est un appel `claude -p` ; la session est reprise avec `--resume`, ce qui
permet à Pol de répondre aux questions de l'agent puis de le relancer.
"""

import asyncio
import json
import os
from dataclasses import dataclass
from typing import Protocol

# Ce qui engage l'utilisateur reste bloqué tant qu'il n'a pas validé.
SENSITIVE_TOOLS = ("Bash(git push:*)",)
WORK_TOOLS = ("Read", "Edit", "Write", "Glob", "Grep", "Bash")

BRIEF = (
    "Tu travailles pour Pol, l'assistant de l'utilisateur, qui te transmet ses demandes. "
    "Quand tu as besoin d'une décision ou d'un accord pour continuer, arrête-toi et termine "
    "ton message par une seule question claire. Quand tu as fini, termine par un compte rendu "
    "court : ce qui est fait, ce qui reste."
)


# Claude Code doit utiliser la connexion de l'utilisateur (son abonnement) :
# une clé API dans l'environnement passerait avant et serait facturée à l'usage.
API_BILLING_VARS = ("ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN")


def agent_env() -> dict[str, str]:
    return {k: v for k, v in os.environ.items() if k not in API_BILLING_VARS}


@dataclass(frozen=True)
class Turn:
    ok: bool
    text: str
    session_id: str | None


class Agent(Protocol):
    name: str
    label: str

    async def run(
        self, project_dir: str, prompt: str, session_id: str | None, allow_sensitive: bool
    ) -> Turn: ...


class ClaudeCode:
    name = "claude"
    label = "Claude Code"

    def __init__(self, binary: str = "claude"):
        self.binary = binary

    def command(self, session_id: str | None, allow_sensitive: bool) -> list[str]:
        cmd = [self.binary, "-p", "--output-format", "json", "--permission-mode", "acceptEdits"]
        cmd += ["--append-system-prompt", BRIEF, "--allowedTools", *WORK_TOOLS]
        if allow_sensitive:
            cmd += list(SENSITIVE_TOOLS)
        else:
            cmd += ["--disallowedTools", *SENSITIVE_TOOLS]
        if session_id:
            cmd += ["--resume", session_id]
        return cmd

    async def run(
        self, project_dir: str, prompt: str, session_id: str | None = None, allow_sensitive: bool = False
    ) -> Turn:
        proc = await asyncio.create_subprocess_exec(
            *self.command(session_id, allow_sensitive),
            cwd=project_dir,
            env=agent_env(),
            stdin=asyncio.subprocess.PIPE,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
        )
        out, err = await proc.communicate(prompt.encode())
        return parse_result(out.decode(), err.decode(), proc.returncode, session_id)


def parse_result(stdout: str, stderr: str, code: int, session_id: str | None) -> Turn:
    """Lit la sortie `--output-format json` de Claude Code."""
    try:
        data = json.loads(stdout)
    except json.JSONDecodeError:
        return Turn(False, (stderr or stdout).strip()[-2000:] or f"code de sortie {code}", session_id)
    ok = code == 0 and not data.get("is_error", False)
    return Turn(ok, str(data.get("result", "")), data.get("session_id") or session_id)


AGENTS: dict[str, Agent] = {ClaudeCode.name: ClaudeCode()}
