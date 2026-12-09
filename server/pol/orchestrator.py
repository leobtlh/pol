"""Confier une tâche à un agent, suivre ses tours, appliquer la règle d'autonomie."""

import asyncio
from typing import Protocol

from . import store as st
from .agents import Agent
from .policy import Action, Assessment, decide

# Au-delà, Pol arrête de répondre seul et rend la main à l'utilisateur.
MAX_AUTO_ANSWERS = 5


class Assessor(Protocol):
    async def assess(self, thread: str, last_message: str) -> Assessment: ...


def thread_text(task: st.Task) -> str:
    names = {st.POL: "Pol", st.AGENT: task.agent, st.USER: "Utilisateur"}
    return "\n".join(f"{names[m.author]} : {m.text}" for m in task.messages)


class Orchestrator:
    def __init__(self, store: st.Store, agents: dict[str, Agent], assessor: Assessor):
        self.store = store
        self.agents = agents
        self.assessor = assessor
        self.jobs: set[asyncio.Task] = set()

    def delegate(self, agent: str, project_dir: str, title: str, instruction: str) -> int:
        if agent not in self.agents:
            raise ValueError(f"agent inconnu : {agent}")
        task_id = self.store.create_task(title, agent, project_dir)
        self.store.add_message(task_id, st.POL, instruction)
        self._start(task_id, instruction, allow_sensitive=False)
        return task_id

    def reply(self, task_id: int, text: str, allow_sensitive: bool = False) -> None:
        """L'utilisateur répond à l'agent, corrige Pol, ou valide une action sensible."""
        self.store.add_message(task_id, st.USER, text)
        self.store.update_task(task_id, status=st.RUNNING)
        self._start(task_id, text, allow_sensitive)

    async def wait(self) -> None:
        while self.jobs:
            await asyncio.gather(*list(self.jobs))

    def _start(self, task_id: int, prompt: str, allow_sensitive: bool) -> None:
        job = asyncio.create_task(self._work(task_id, prompt, allow_sensitive))
        self.jobs.add(job)
        job.add_done_callback(self.jobs.discard)

    async def _work(self, task_id: int, prompt: str, allow_sensitive: bool) -> None:
        answered = 0
        while (answer := await self._turn(task_id, prompt, allow_sensitive)) is not None:
            if answered == MAX_AUTO_ANSWERS:
                # Trop d'allers-retours sans l'utilisateur : on lui rend la main.
                self.store.update_task(task_id, status=st.WAITING)
                return
            self.store.add_message(task_id, st.POL, answer, auto=True)
            answered += 1
            prompt, allow_sensitive = answer, False

    async def _turn(self, task_id: int, prompt: str, allow_sensitive: bool) -> str | None:
        """Un tour de l'agent. Renvoie la réponse de Pol s'il répond seul, sinon None."""
        task = self.store.task(task_id)
        turn = await self.agents[task.agent].run(task.project_dir, prompt, task.session_id, allow_sensitive)
        self.store.update_task(task_id, session_id=turn.session_id)
        self.store.add_message(task_id, st.AGENT, turn.text)
        if not turn.ok:
            self.store.update_task(task_id, status=st.FAILED)
            return None
        assessment = await self.assessor.assess(thread_text(self.store.task(task_id)), turn.text)
        decision = decide(self.store.setting("autonomy"), assessment)
        if decision.action is Action.ANSWER:
            return decision.answer
        status = st.DONE if decision.action is Action.FINISH else st.WAITING
        self.store.update_task(task_id, status=status)
        return None
