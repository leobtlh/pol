import json
import stat

from pol.agents import ClaudeCode, parse_result


def test_command_blocks_push_by_default():
    cmd = ClaudeCode().command(None, allow_sensitive=False)
    assert cmd[cmd.index("--disallowedTools") + 1] == "Bash(git push:*)"
    assert "--resume" not in cmd


def test_command_allows_push_once_validated_and_resumes():
    cmd = ClaudeCode().command("s-1", allow_sensitive=True)
    assert "--disallowedTools" not in cmd
    assert "Bash(git push:*)" in cmd
    assert cmd[-2:] == ["--resume", "s-1"]


def test_parse_success():
    out = json.dumps({"result": "Fini.", "session_id": "s-2", "is_error": False})
    turn = parse_result(out, "", 0, None)
    assert (turn.ok, turn.text, turn.session_id) == (True, "Fini.", "s-2")


def test_parse_error_flag_and_exit_code():
    out = json.dumps({"result": "Quota", "session_id": "s-3", "is_error": True})
    assert not parse_result(out, "", 0, None).ok
    assert not parse_result(json.dumps({"result": "x"}), "", 1, None).ok


def test_parse_garbage_keeps_session_and_reports_stderr():
    turn = parse_result("pas du json", "boom", 2, "s-4")
    assert (turn.ok, turn.text, turn.session_id) == (False, "boom", "s-4")


async def test_run_pipes_prompt_to_the_binary(tmp_path):
    fake = tmp_path / "claude"
    fake.write_text(
        "#!/bin/sh\n"
        'prompt=$(cat)\n'
        'printf \'{"result": "recu: %s", "session_id": "s-9"}\' "$prompt"\n'
    )
    fake.chmod(fake.stat().st_mode | stat.S_IEXEC)
    turn = await ClaudeCode(str(fake)).run(str(tmp_path), "bonjour")
    assert (turn.ok, turn.text, turn.session_id) == (True, "recu: bonjour", "s-9")


def test_claude_code_runs_on_the_user_login_not_an_api_key(monkeypatch):
    from pol.agents import agent_env

    monkeypatch.setenv("ANTHROPIC_API_KEY", "sk-test")
    monkeypatch.setenv("ANTHROPIC_AUTH_TOKEN", "tok")
    env = agent_env()
    assert "ANTHROPIC_API_KEY" not in env and "ANTHROPIC_AUTH_TOKEN" not in env and "PATH" in env
