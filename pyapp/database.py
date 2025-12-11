from __future__ import annotations

from contextlib import contextmanager

from sqlmodel import SQLModel, create_engine, Session

from .config import settings

engine = create_engine(settings.database_url, echo=False)


def init_db() -> None:
    settings.cache_dir.mkdir(parents=True, exist_ok=True)
    SQLModel.metadata.create_all(engine)


def get_session() -> Session:
    with Session(engine) as session:
        yield session


@contextmanager
def session_scope() -> Session:
    with Session(engine) as session:
        yield session
