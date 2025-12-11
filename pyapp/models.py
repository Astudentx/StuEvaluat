from __future__ import annotations

from datetime import datetime
from typing import Optional

from sqlmodel import Field, SQLModel


class Dataset(SQLModel, table=True):
    id: Optional[int] = Field(default=None, primary_key=True)
    subject: str = Field(index=True)
    original_name: str
    stored_path: str
    uploaded_at: datetime = Field(default_factory=datetime.utcnow)


class AnalysisRun(SQLModel, table=True):
    id: Optional[int] = Field(default=None, primary_key=True)
    chinese_dataset_id: Optional[int] = Field(default=None, foreign_key="dataset.id")
    math_dataset_id: Optional[int] = Field(default=None, foreign_key="dataset.id")
    status: str = Field(default="pending")
    r_stdout: Optional[str] = None
    r_stderr: Optional[str] = None
    metadata_path: Optional[str] = None
    created_at: datetime = Field(default_factory=datetime.utcnow)
    finished_at: Optional[datetime] = None
