"""Stockage SQLite : tâches confiées, fil de chaque tâche, conversations avec Pol, réglages."""

import os
import sqlite3
import time
from dataclasses import dataclass, field
from pathlib import Path

SCHEMA = """
CREATE TABLE IF NOT EXISTS tasks (
    id INTEGER PRIMARY KEY,
    title TEXT NOT NULL,
    agent TEXT NOT NULL,
    project_dir TEXT NOT NULL,
    status TEXT NOT NULL,
    session_id TEXT,
    created_at REAL NOT NULL,
    updated_at REAL NOT NULL
);
CREATE TABLE IF NOT EXISTS messages (
    id INTEGER PRIMARY KEY,
    task_id INTEGER NOT NULL REFERENCES tasks(id),
    author TEXT NOT NULL,
    text TEXT NOT NULL,
    auto INTEGER NOT NULL DEFAULT 0,
    created_at REAL NOT NULL
);
CREATE TABLE IF NOT EXISTS settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS said (
    id INTEGER PRIMARY KEY,
    conversation TEXT NOT NULL,
    from_pol INTEGER NOT NULL,
    text TEXT NOT NULL,
    created_at REAL NOT NULL
);
CREATE INDEX IF NOT EXISTS said_by_conversation ON said (conversation, id);
"""

# Statuts d'une tâche, tels qu'affichés dans l'onglet Tâches.
RUNNING = "en_cours"
WAITING = "a_valider"
DONE = "termine"
FAILED = "echec"

# Auteurs d'un message du fil.
POL = "pol"
AGENT = "agent"
USER = "user"

DEFAULTS = {"autonomy": "evident", "voice": "aurore"}


@dataclass
class Message:
    id: int
    author: str
    text: str
    auto: bool
    created_at: float


@dataclass
class Line:
    """Une réplique d'une conversation avec Pol (appel ou clavier)."""

    from_pol: bool
    text: str
    created_at: float


@dataclass
class Conversation:
    id: str
    started_at: float
    updated_at: float
    opening: str
    lines: int


def default_path() -> str:
    path = Path(os.environ.get("POL_DB", Path.home() / ".local/share/pol/pol.db"))
    path.parent.mkdir(parents=True, exist_ok=True)
    return str(path)


@dataclass
class Task:
    id: int
    title: str
    agent: str
    project_dir: str
    status: str
    session_id: str | None
    created_at: float
    updated_at: float
    messages: list[Message] = field(default_factory=list)


class Store:
    def __init__(self, path: str = ":memory:"):
        # Le serveur et l'agent vocal écrivent dans la même base : on attend un verrou plutôt que d'échouer.
        self.db = sqlite3.connect(path, check_same_thread=False, timeout=10)
        self.db.row_factory = sqlite3.Row
        self.db.executescript(SCHEMA)

    def create_task(self, title: str, agent: str, project_dir: str) -> int:
        now = time.time()
        cur = self.db.execute(
            "INSERT INTO tasks (title, agent, project_dir, status, created_at, updated_at)"
            " VALUES (?, ?, ?, ?, ?, ?)",
            (title, agent, project_dir, RUNNING, now, now),
        )
        self.db.commit()
        return cur.lastrowid

    def update_task(self, task_id: int, **fields) -> None:
        fields["updated_at"] = time.time()
        columns = ", ".join(f"{name} = ?" for name in fields)
        self.db.execute(f"UPDATE tasks SET {columns} WHERE id = ?", (*fields.values(), task_id))
        self.db.commit()

    def add_message(self, task_id: int, author: str, text: str, auto: bool = False) -> None:
        self.db.execute(
            "INSERT INTO messages (task_id, author, text, auto, created_at) VALUES (?, ?, ?, ?, ?)",
            (task_id, author, text, int(auto), time.time()),
        )
        self.update_task(task_id)

    def task(self, task_id: int) -> Task | None:
        row = self.db.execute("SELECT * FROM tasks WHERE id = ?", (task_id,)).fetchone()
        if row is None:
            return None
        rows = self.db.execute(
            "SELECT id, author, text, auto, created_at FROM messages WHERE task_id = ? ORDER BY id",
            (task_id,),
        ).fetchall()
        messages = [Message(r["id"], r["author"], r["text"], bool(r["auto"]), r["created_at"]) for r in rows]
        return Task(**dict(row), messages=messages)

    def tasks(self) -> list[Task]:
        rows = self.db.execute("SELECT * FROM tasks ORDER BY updated_at DESC").fetchall()
        return [Task(**dict(row)) for row in rows]

    def setting(self, key: str) -> str:
        row = self.db.execute("SELECT value FROM settings WHERE key = ?", (key,)).fetchone()
        return row["value"] if row else DEFAULTS[key]

    def set_setting(self, key: str, value: str) -> None:
        self.db.execute(
            "INSERT INTO settings (key, value) VALUES (?, ?)"
            " ON CONFLICT(key) DO UPDATE SET value = excluded.value",
            (key, value),
        )
        self.db.commit()

    def record(self, conversation: str, from_pol: bool, text: str) -> None:
        if not text.strip():
            return
        self.db.execute(
            "INSERT INTO said (conversation, from_pol, text, created_at) VALUES (?, ?, ?, ?)",
            (conversation, int(from_pol), text.strip(), time.time()),
        )
        self.db.commit()

    def conversations(self, limit: int = 100) -> list[Conversation]:
        rows = self.db.execute(
            "SELECT conversation, MIN(created_at) AS started, MAX(created_at) AS updated, COUNT(*) AS n,"
            " (SELECT text FROM said f WHERE f.conversation = s.conversation ORDER BY from_pol, id LIMIT 1) AS opening"
            " FROM said s GROUP BY conversation ORDER BY updated DESC LIMIT ?",
            (limit,),
        ).fetchall()
        return [Conversation(r["conversation"], r["started"], r["updated"], r["opening"], r["n"]) for r in rows]

    def conversation(self, conversation: str) -> list[Line]:
        rows = self.db.execute(
            "SELECT from_pol, text, created_at FROM said WHERE conversation = ? ORDER BY id", (conversation,)
        ).fetchall()
        return [Line(bool(r["from_pol"]), r["text"], r["created_at"]) for r in rows]
