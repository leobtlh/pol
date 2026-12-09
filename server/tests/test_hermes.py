import json

import httpx

from pol.hermes import CAUTIOUS, Hermes, HermesError, output_text, parse_assessment


def message(text, phase=None):
    item = {"type": "message", "role": "assistant", "content": [{"type": "output_text", "text": text}]}
    return item | ({"phase": phase} if phase else {})


def hermes_replying(reply, status=200):
    seen = []

    def handle(request):
        seen.append((request.headers["Authorization"], json.loads(request.content)))
        return httpx.Response(status, json=reply)

    client = httpx.AsyncClient(transport=httpx.MockTransport(handle))
    return Hermes("http://hermes/", "cle", client), seen


def test_output_text_keeps_only_the_final_message():
    response = {"output": [
        {"type": "function_call", "name": "terminal"},
        message("Je regarde…", phase="commentary"),
        message("C'est fait."),
    ]}
    assert output_text(response) == "C'est fait."


async def test_ask_uses_the_named_conversation_and_the_key():
    hermes, seen = hermes_replying({"output": [message("Salut Léo.")]})
    assert await hermes.ask("salut", conversation="appel") == "Salut Léo."
    auth, body = seen[0]
    assert auth == "Bearer cle"
    assert body == {"model": "pol", "input": "salut", "conversation": "appel"}


async def test_ask_without_conversation_is_not_stored():
    hermes, seen = hermes_replying({"output": []})
    await hermes.ask("question")
    assert seen[0][1]["store"] is False and "conversation" not in seen[0][1]


async def test_ask_turns_http_failures_into_hermes_error():
    hermes, _ = hermes_replying({"error": "x"}, status=502)
    try:
        await hermes.ask("salut")
    except HermesError as exc:
        assert "502" in str(exc)
    else:
        raise AssertionError("HermesError attendue")


async def test_assess_reads_the_json_in_the_reply():
    reply = 'Voilà : {"is_question": true, "sensitive": false, "answer": "CHF", "confident": true}'
    hermes, seen = hermes_replying({"output": [message(reply)]})
    assessment = await hermes.assess("fil", "Quelle devise ?")
    assert assessment.answer == "CHF" and assessment.confident
    assert "Quelle devise ?" in seen[0][1]["input"]


async def test_assess_is_cautious_when_hermes_fails():
    hermes, _ = hermes_replying({}, status=500)
    assert await hermes.assess("fil", "?") == CAUTIOUS


def test_parse_assessment_is_cautious_on_garbage():
    assert parse_assessment("pas de JSON") == CAUTIOUS
    assert parse_assessment('{"is_question": "peut-être"}') == CAUTIOUS


def test_from_env_and_ready(monkeypatch):
    monkeypatch.setenv("HERMES_URL", "http://h:1")
    monkeypatch.delenv("HERMES_API_KEY", raising=False)
    hermes = Hermes.from_env()
    assert hermes.base_url == "http://h:1" and not hermes.ready()
