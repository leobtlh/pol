import pytest

from conftest import EASY, PUSH, REPORT, ok
from pol import orchestrator as orch
from pol import store as st
from pol.agents import Turn


async def test_a_finished_report_closes_the_task(store, make_orchestrator):
    o, agent, _ = make_orchestrator([ok("Fini, tests verts.")], [REPORT])
    task_id = o.delegate("claude", "/tmp/x", "Page de paiement", "Code la page de paiement.")
    await o.wait()
    task = store.task(task_id)
    assert task.status == st.DONE
    assert task.session_id == "s-1"
    assert [m.author for m in task.messages] == [st.POL, st.AGENT]
    assert agent.calls == [("Code la page de paiement.", None, False)]


async def test_pol_answers_alone_then_resumes_the_session(store, make_orchestrator):
    o, agent, assessor = make_orchestrator([ok("Quelle devise ?"), ok("Fini.")], [EASY, REPORT])
    task_id = o.delegate("claude", "/tmp/x", "Paiement", "Code le paiement.")
    await o.wait()
    task = store.task(task_id)
    assert task.status == st.DONE
    auto = [m for m in task.messages if m.auto]
    assert [(m.author, m.text) for m in auto] == [(st.POL, "CHF")]
    assert agent.calls[1] == ("CHF", "s-1", False)
    assert "Pol : Code le paiement." in assessor.threads[0]


async def test_a_push_waits_for_the_user_then_runs_with_permission(store, make_orchestrator):
    o, agent, _ = make_orchestrator([ok("Je peux pousser sur main ?"), ok("Poussé.")], [PUSH, REPORT])
    task_id = o.delegate("claude", "/tmp/x", "Paiement", "Code le paiement.")
    await o.wait()
    assert store.task(task_id).status == st.WAITING
    o.reply(task_id, "Oui, vas-y.", allow_sensitive=True)
    assert store.task(task_id).status == st.RUNNING
    await o.wait()
    assert store.task(task_id).status == st.DONE
    assert agent.calls[1] == ("Oui, vas-y.", "s-1", True)
    assert store.task(task_id).messages[2].author == st.USER


async def test_level_jamais_forwards_even_easy_questions(store, make_orchestrator):
    store.set_setting("autonomy", "jamais")
    o, _, _ = make_orchestrator([ok("Quelle devise ?")], [EASY])
    task_id = o.delegate("claude", "/tmp/x", "Paiement", "Code le paiement.")
    await o.wait()
    assert store.task(task_id).status == st.WAITING


async def test_agent_failure_marks_the_task_failed(store, make_orchestrator):
    o, _, assessor = make_orchestrator([Turn(False, "quota atteint", None)], [])
    task_id = o.delegate("claude", "/tmp/x", "Paiement", "Code le paiement.")
    await o.wait()
    assert store.task(task_id).status == st.FAILED
    assert store.task(task_id).messages[-1].text == "quota atteint"
    assert assessor.threads == []


async def test_pol_stops_answering_alone_after_the_cap(store, make_orchestrator, monkeypatch):
    monkeypatch.setattr(orch, "MAX_AUTO_ANSWERS", 2)
    o, agent, _ = make_orchestrator([ok("?")] * 3, [EASY] * 3)
    task_id = o.delegate("claude", "/tmp/x", "Boucle", "Fais.")
    await o.wait()
    assert store.task(task_id).status == st.WAITING
    assert len(agent.calls) == 3
    assert len([m for m in store.task(task_id).messages if m.auto]) == 2


def test_unknown_agent_is_rejected(make_orchestrator):
    o, _, _ = make_orchestrator([], [])
    with pytest.raises(ValueError):
        o.delegate("gemini", "/tmp/x", "t", "i")
