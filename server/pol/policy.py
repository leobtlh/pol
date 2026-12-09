"""Règle « Répondre aux agents à ma place ».

Quand un agent rend la main, Pol classe son message (compte rendu ou question,
sensible ou non, réponse connue ou non), puis cette règle décide : la tâche est
finie, Pol répond seul, ou il transmet à l'utilisateur.
"""

from dataclasses import dataclass
from enum import Enum

from pydantic import BaseModel, Field

LEVELS = ("jamais", "evident", "toujours")


class Assessment(BaseModel):
    """Lecture du dernier message d'un agent, produite par le modèle de Pol."""

    is_question: bool = Field(description="L'agent attend une réponse ou un accord pour continuer.")
    sensitive: bool = Field(
        description="La suite engage l'utilisateur : push de code, envoi, paiement, réservation, suppression."
    )
    answer: str | None = Field(
        default=None, description="La réponse que Pol donnerait, ou null s'il ne sait pas."
    )
    confident: bool = Field(
        default=False,
        description="La réponse découle sans doute possible des préférences ou de l'historique connus.",
    )


class Action(Enum):
    FINISH = "finish"
    ANSWER = "answer"
    ASK_USER = "ask_user"


@dataclass(frozen=True)
class Decision:
    action: Action
    answer: str | None = None


def decide(level: str, assessment: Assessment) -> Decision:
    if level not in LEVELS:
        raise ValueError(f"niveau d'autonomie inconnu : {level}")
    if not assessment.is_question:
        return Decision(Action.FINISH)
    if assessment.sensitive or not assessment.answer or not _may_answer(level, assessment):
        return Decision(Action.ASK_USER)
    return Decision(Action.ANSWER, assessment.answer)


def _may_answer(level: str, assessment: Assessment) -> bool:
    if level == "toujours":
        return True
    return level == "evident" and assessment.confident
