import pytest

from pol.agents import Turn
from pol.orchestrator import Orchestrator
from pol.policy import Assessment
from pol.store import Store


class ScriptedAgent:
    """Agent qui rejoue des tours écrits d'avance et garde la trace des appels."""

    name = "claude"
    label = "Claude Code"

    def __init__(self, turns):
        self.turns = list(turns)
        self.calls = []

    async def run(self, project_dir, prompt, session_id=None, allow_sensitive=False):
        self.calls.append((prompt, session_id, allow_sensitive))
        return self.turns.pop(0)


class ScriptedAssessor:
    def __init__(self, assessments):
        self.assessments = list(assessments)
        self.threads = []

    async def assess(self, thread, last_message):
        self.threads.append(thread)
        return self.assessments.pop(0)


def ok(text, session="s-1"):
    return Turn(True, text, session)


REPORT = Assessment(is_question=False, sensitive=False)
EASY = Assessment(is_question=True, sensitive=False, answer="CHF", confident=True)
PUSH = Assessment(is_question=True, sensitive=True, answer="oui", confident=True)


@pytest.fixture
def store():
    return Store()


@pytest.fixture
def make_orchestrator(store):
    def make(turns, assessments):
        agent = ScriptedAgent(turns)
        assessor = ScriptedAssessor(assessments)
        return Orchestrator(store, {"claude": agent}, assessor), agent, assessor

    return make
