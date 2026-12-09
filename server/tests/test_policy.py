import pytest

from pol.policy import Action, Assessment, decide

REPORT = Assessment(is_question=False, sensitive=False)
EASY = Assessment(is_question=True, sensitive=False, answer="CHF", confident=True)
GUESS = Assessment(is_question=True, sensitive=False, answer="CHF", confident=False)
UNKNOWN = Assessment(is_question=True, sensitive=False, answer=None)
PUSH = Assessment(is_question=True, sensitive=True, answer="oui", confident=True)


@pytest.mark.parametrize("level", ["jamais", "evident", "toujours"])
def test_a_report_finishes_the_task(level):
    assert decide(level, REPORT).action is Action.FINISH


@pytest.mark.parametrize("level", ["jamais", "evident", "toujours"])
def test_sensitive_questions_always_go_to_the_user(level):
    assert decide(level, PUSH).action is Action.ASK_USER


@pytest.mark.parametrize("level", ["evident", "toujours"])
def test_pol_never_answers_without_an_answer(level):
    assert decide(level, UNKNOWN).action is Action.ASK_USER


@pytest.mark.parametrize(
    ("level", "assessment", "expected"),
    [
        ("jamais", EASY, Action.ASK_USER),
        ("evident", EASY, Action.ANSWER),
        ("evident", GUESS, Action.ASK_USER),
        ("toujours", GUESS, Action.ANSWER),
    ],
)
def test_autonomy_levels(level, assessment, expected):
    assert decide(level, assessment).action is expected


def test_the_answer_is_passed_on():
    assert decide("evident", EASY).answer == "CHF"


def test_unknown_level_is_rejected():
    with pytest.raises(ValueError):
        decide("parfois", EASY)
