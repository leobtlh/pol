"""L'appel vocal : LiveKit transporte l'audio, AssemblyAI écoute et parle, Hermes répond.

Lancement : `uv run python -m pol.voice dev` (avec LIVEKIT_URL, LIVEKIT_API_KEY,
LIVEKIT_API_SECRET, ASSEMBLYAI_API_KEY, HERMES_URL et HERMES_API_KEY).
"""

import asyncio
import os
import re

from livekit import api as lk
from livekit.agents import Agent, AgentServer, AgentSession, JobContext, StopResponse, cli

from . import store as st
from .connectors import Connectors
from .hermes import Hermes, HermesError

AGENT_NAME = "pol"
# Les voix proposées dans les réglages : identifiants du catalogue AssemblyAI (tableau de bord,
# « Copy voice ID »). La voix est relue au début de chaque appel.
VOICES = {
    "aurore": "77789d6d-afa4-53db-a401-5ab18ba74a99",  # jeune femme, vive et expressive
    "oceane": "f71d190d-e1f8-5d8c-870d-09d3a0c355f8",  # jeune femme
    "donatien": "aai-donatien",  # homme, énergique et posé
}


def voice_id(store: st.Store) -> str:
    """La voix choisie dans les réglages ; une valeur inconnue retombe sur la voix par défaut."""
    return VOICES.get(store.setting("voice"), VOICES[st.DEFAULTS["voice"]])
SORRY = "Désolé, je n'arrive pas à réfléchir pour l'instant. Tu peux répéter ?"
SLOW = "Ça me prend plus de temps que prévu. Redemande-moi dans un instant."
# Au-delà, on ne laisse pas l'utilisateur dans le silence.
ANSWER_TIMEOUT = float(os.environ.get("POL_ANSWER_TIMEOUT", "60"))
# Ce qui est dit à voix haute ne se lit pas : pas de mise en forme, des phrases courtes.
SPOKEN = (
    "Tu es en appel vocal : ta réponse sera lue à voix haute. Deux ou trois phrases courtes, "
    "sans markdown, sans liste, sans astérisque, sans lien ni identifiant technique. "
    "La transcription écrit parfois « Paul » : c'est ton nom, Pol."
)
MARKUP = re.compile(r"[*`#>]+|^\s*(?:[-•]|\d+[.)])\s+", re.MULTILINE)


def speakable(text: str) -> str:
    """Retire la mise en forme qu'un modèle glisse malgré la consigne : la voix la lirait."""
    return re.sub(r"\s+", " ", MARKUP.sub("", text)).strip()


async def answer(hermes: Hermes, text: str, call: str, briefing: str = "", timeout: float | None = None) -> str:
    try:
        async with asyncio.timeout(timeout or ANSWER_TIMEOUT):
            reply = await hermes.ask(text, conversation=f"appel-{call}", instructions=f"{SPOKEN}\n\n{briefing}".strip())
            return speakable(reply) or SORRY
    except TimeoutError:
        return SLOW
    except HermesError:
        return SORRY


def call_token(room: str, identity: str = "utilisateur") -> str:
    """Jeton pour rejoindre la salle `room`, où l'agent Pol est envoyé d'office."""
    grants = lk.VideoGrants(room_join=True, room=room)
    config = lk.RoomConfiguration(agents=[lk.RoomAgentDispatch(agent_name=AGENT_NAME)])
    token = lk.AccessToken(os.environ["LIVEKIT_API_KEY"], os.environ["LIVEKIT_API_SECRET"])
    return token.with_identity(identity).with_grants(grants).with_room_config(config).to_jwt()


class Pol(Agent):
    """L'agent de l'appel : chaque phrase entendue part chez Hermes, sa réponse est dite."""

    def __init__(self, hermes: Hermes, call: str, connectors: Connectors | None = None, store: st.Store | None = None):
        super().__init__(instructions="")
        self.hermes = hermes
        self.call = call
        self.connectors = connectors or Connectors()
        # Chaque réplique est gardée : l'app affiche l'historique des appels.
        self.store = store or st.Store()

    async def on_enter(self):
        # L'état des connexions se charge pendant que l'on dit bonjour : la première réponse ne l'attend pas.
        self.connectors.warm()

    async def on_user_turn_completed(self, turn_ctx, new_message):
        # Pas de LLM dans la session : c'est Hermes qui répond, puis on coupe le pipeline.
        heard = new_message.text_content or ""
        self.store.record(self.call, False, heard)
        briefing = await self.connectors.briefing()
        reply = await answer(self.hermes, heard, self.call, briefing)
        self.store.record(self.call, True, reply)
        self.session.say(reply)
        raise StopResponse()


async def entry(ctx: JobContext):  # pragma: no cover - nécessite LiveKit et AssemblyAI réels
    from livekit.plugins import assemblyai

    store = st.Store(st.default_path())
    session = AgentSession(
        # « Pol » est souvent entendu « Paul » : on l'indique à la transcription.
        stt=assemblyai.STT(model="universal-3-6-pro", language_codes="fr", keyterms_prompt=["Pol", "Claude", "Claude Code"]),
        tts=assemblyai.TTS(voice=voice_id(store), language="french"),
        turn_detection="stt",
    )
    # C'est l'utilisateur qui parle en premier : Pol attend, comme au téléphone.
    agent = Pol(Hermes.from_env(), ctx.room.name, store=store)
    await session.start(agent=agent, room=ctx.room)


if __name__ == "__main__":  # pragma: no cover
    # Référence par le nom du module (et non __main__) : chaque appel tourne dans un sous-processus.
    from pol.voice import entry as module_entry

    from livekit.agents.worker import ServerEnvOption

    # Pol a un seul utilisateur : un processus d'appel préchauffé suffit (12 par défaut en production,
    # de quoi saturer un petit serveur), et un appel est accepté même quand la machine est chargée.
    server = AgentServer(
        num_idle_processes=ServerEnvOption(dev_default=0, prod_default=1),
        load_threshold=ServerEnvOption(dev_default=float("inf"), prod_default=0.95),
    )
    server.rtc_session(module_entry, agent_name=AGENT_NAME)
    cli.run_app(server)
