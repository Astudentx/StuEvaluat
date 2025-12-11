from __future__ import annotations

import shutil
import subprocess
import uuid
from datetime import datetime
from pathlib import Path
from typing import Optional

from fastapi import UploadFile
from sqlmodel import Session, select

from .config import settings
from .models import AnalysisRun, Dataset


ALLOWED_SUBJECTS = {"chinese", "math"}


def save_dataset(subject: str, upload: UploadFile, session: Session) -> Dataset:
    if subject not in ALLOWED_SUBJECTS:
        raise ValueError(f"Unsupported subject: {subject}")

    settings.rawdata_dir.mkdir(parents=True, exist_ok=True)
    suffix = Path(upload.filename or "dataset").suffix or ".xlsx"
    stamped = f"{datetime.utcnow().strftime('%Y%m%d%H%M%S')}_{uuid.uuid4().hex}{suffix}"
    stored_path = settings.rawdata_dir / stamped

    with stored_path.open("wb") as buffer:
        shutil.copyfileobj(upload.file, buffer)

    return _create_dataset(
        subject=subject,
        original_name=upload.filename or stamped,
        stored_path=stored_path,
        session=session,
    )


def register_dataset_from_path(subject: str, file_path: Path, session: Session) -> Dataset:
    if subject not in ALLOWED_SUBJECTS:
        raise ValueError(f"Unsupported subject: {subject}")

    file_path = Path(file_path)
    if not file_path.exists():
        raise FileNotFoundError(f"Input file not found: {file_path}")

    settings.rawdata_dir.mkdir(parents=True, exist_ok=True)
    stamped = f"{subject}_{datetime.utcnow().strftime('%Y%m%d%H%M%S')}_{file_path.name}"
    stored_path = settings.rawdata_dir / stamped
    shutil.copyfile(file_path, stored_path)

    return _create_dataset(
        subject=subject,
        original_name=file_path.name,
        stored_path=stored_path,
        session=session,
    )


def latest_dataset_for_subject(subject: str, session: Session) -> Optional[Dataset]:
    statement = (
        select(Dataset)
        .where(Dataset.subject == subject)
        .order_by(Dataset.uploaded_at.desc())
    )
    return session.exec(statement).first()


def run_r_analysis(session: Session,
                   chinese_dataset_id: Optional[int] = None,
                   math_dataset_id: Optional[int] = None) -> AnalysisRun:
    chinese_dataset = _resolve_dataset("chinese", chinese_dataset_id, session)
    math_dataset = _resolve_dataset("math", math_dataset_id, session)

    if not chinese_dataset or not math_dataset:
        raise ValueError("Both chinese and math datasets are required to run analysis.")

    analysis = AnalysisRun(
        status="running",
        chinese_dataset_id=chinese_dataset.id,
        math_dataset_id=math_dataset.id,
    )
    session.add(analysis)
    session.commit()
    session.refresh(analysis)

    cmd = [
        "Rscript",
        str(settings.r_script),
        "--chinese",
        chinese_dataset.stored_path,
        "--math",
        math_dataset.stored_path,
        "--figures-dir",
        str(settings.figures_dir),
        "--tables-dir",
        str(settings.tables_dir),
        "--cache-dir",
        str(settings.cache_dir),
    ]

    try:
        completed = subprocess.run(
            cmd,
            check=True,
            capture_output=True,
            text=True,
            cwd=settings.base_dir,
        )
        analysis.status = "succeeded"
        analysis.r_stdout = completed.stdout
        analysis.r_stderr = completed.stderr
        metadata_path = settings.cache_dir / "analysis_metadata.json"
        analysis.metadata_path = str(metadata_path) if metadata_path.exists() else None
    except subprocess.CalledProcessError as exc:
        analysis.status = "failed"
        analysis.r_stdout = exc.stdout
        analysis.r_stderr = exc.stderr
    finally:
        analysis.finished_at = datetime.utcnow()
        session.add(analysis)
        session.commit()
        session.refresh(analysis)

    return analysis


def _resolve_dataset(subject: str, dataset_id: Optional[int], session: Session) -> Optional[Dataset]:
    if dataset_id:
        dataset = session.get(Dataset, dataset_id)
        if dataset and dataset.subject != subject:
            raise ValueError(f"Dataset {dataset_id} subject mismatch: expected {subject}")
        return dataset
    return latest_dataset_for_subject(subject, session)


def _create_dataset(subject: str, original_name: str, stored_path: Path, session: Session) -> Dataset:
    dataset = Dataset(
        subject=subject,
        original_name=original_name,
        stored_path=str(stored_path),
    )
    session.add(dataset)
    session.commit()
    session.refresh(dataset)
    return dataset
