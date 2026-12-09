import asyncio

import jwt
from livekit.agents import llm

from pol.hermes import HermesError
import pytest
from livekit.agents import StopResponse

from pol.voice import AGENT_NAME, SLOW, SORRY, SPOKEN, Pol, answer, call_token, speakable


class Brain:
    def __init__(self, reply=None, fail=False, delay=0):
        self.reply, self.fail, self.delay, self.calls = reply, fail, delay, []

    async def ask(self, text, conversation=None, instructions=None):
        self.calls.append((text, conversation))
        self.instructions = instructions
        await asyncio.sleep(self.delay)
        if self.fail:
            raise HermesError("délai")
        return self.reply


async def test_answer_uses_one_conversation_per_call():
    brain = Brain("Je lance Claude.")
    assert await answer(brain, "lance Claude", "appel-x") == "Je lance Claude."
    assert brain.calls == [("lance Claude", "appel-appel-x")]


async def test_answer_apologises_instead_of_going_silent():
    assert await answer(Brain(fail=True), "?", "c") == SORRY
    assert await answer(Brain(""), "?", "c") == SORRY


def test_call_token_joins_the_room_and_dispatches_pol(monkeypatch):
    monkeypatch.setenv("LIVEKIT_API_KEY", "devkey")
    monkeypatch.setenv("LIVEKIT_API_SECRET", "secret-de-test-assez-long-pour-hs256")
    claims = jwt.decode(call_token("appel-1"), options={"verify_signature": False})
    assert claims["video"]["room"] == "appel-1" and claims["video"]["roomJoin"] is True
    assert claims["roomConfig"]["agents"][0]["agentName"] == AGENT_NAME


class Session:
    def __init__(self):
        self.said = []

    def say(self, text):
        self.said.append(text)


async def test_pol_agent_says_what_hermes_answers(monkeypatch):
    brain, session = Brain("Il a fini."), Session()
    from pol.store import Store

    store = Store()
    agent = Pol(brain, "salle-1", Briefed(), store)
    monkeypatch.setattr(Pol, "session", property(lambda self: session))
    await agent.on_enter()
    assert agent.connectors.warmed
    heard = llm.ChatMessage(role="user", content=["Où en est Claude ?"])
    with pytest.raises(StopResponse):
        await agent.on_user_turn_completed(llm.ChatContext(), heard)
    assert brain.calls == [("Où en est Claude ?", "appel-salle-1")] and session.said == ["Il a fini."]
    assert brain.instructions.startswith(SPOKEN) and brain.instructions.endswith("Reliés : Gmail.")
    assert [(l.from_pol, l.text) for l in store.conversation("salle-1")] == [(False, "Où en est Claude ?"), (True, "Il a fini.")]


class Briefed:
    warmed = False

    def warm(self):
        self.warmed = True

    async def briefing(self):
        return "Reliés : Gmail."


def test_speakable_drops_markdown_the_voice_would_read():
    assert speakable("Deux comptes :\n1. **gmail_a** : actif\n- `b` : en attente") == "Deux comptes : gmail_a : actif b : en attente"


async def test_answer_says_it_is_slow_instead_of_staying_silent():
    assert await answer(Brain("trop tard", delay=1), "?", "c", timeout=0.05) == SLOW


def test_voice_follows_the_setting_and_falls_back_on_unknown():
    from pol import store as st
    from pol.voice import VOICES, voice_id

    store = st.Store()
    assert voice_id(store) == VOICES["aurore"]
    store.set_setting("voice", "donatien")
    assert voice_id(store) == "aai-donatien"
    store.set_setting("voice", "disparue")
    assert voice_id(store) == VOICES["aurore"]
