from __future__ import annotations

from datetime import datetime
from pathlib import Path
from typing import Optional

from pydantic import BaseModel, Field


class DatasetRead(BaseModel):
    id: int
    subject: str
    original_name: str
    stored_path: Path
    uploaded_at: datetime

    class Config:
        from_attributes = True


class AnalysisCreate(BaseModel):
    chinese_dataset_id: Optional[int] = Field(default=None)
    math_dataset_id: Optional[int] = Field(default=None)


class AnalysisRead(BaseModel):
    id: int
    status: str
    metadata_path: Optional[Path]
    created_at: datetime
    finished_at: Optional[datetime]

    class Config:
        from_attributes = True
