from __future__ import annotations

from fastapi import Depends, FastAPI, File, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from sqlmodel import Session, select

from .database import get_session, init_db
from .models import AnalysisRun, Dataset
from .schemas import AnalysisCreate, AnalysisRead, DatasetRead
from .services import run_r_analysis, save_dataset

app = FastAPI(title="StuEvaluat API", version="0.1.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.on_event("startup")
def on_startup() -> None:
    init_db()


@app.post("/datasets", response_model=DatasetRead)
def upload_dataset(
    subject: str,
    file: UploadFile = File(...),
    session: Session = Depends(get_session),
) -> DatasetRead:
    try:
        dataset = save_dataset(subject=subject, upload=file, session=session)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    return dataset


@app.get("/datasets", response_model=list[DatasetRead])
def list_datasets(session: Session = Depends(get_session)):
    statement = select(Dataset).order_by(Dataset.uploaded_at.desc())
    return session.exec(statement).all()


@app.post("/analyses", response_model=AnalysisRead)
def trigger_analysis(payload: AnalysisCreate, session: Session = Depends(get_session)) -> AnalysisRead:
    try:
        analysis = run_r_analysis(
            session=session,
            chinese_dataset_id=payload.chinese_dataset_id,
            math_dataset_id=payload.math_dataset_id,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    return analysis


@app.get("/analyses", response_model=list[AnalysisRead])
def list_analyses(session: Session = Depends(get_session)):
    statement = select(AnalysisRun).order_by(AnalysisRun.created_at.desc())
    return session.exec(statement).all()


@app.get("/analyses/{analysis_id}", response_model=AnalysisRead)
def get_analysis(analysis_id: int, session: Session = Depends(get_session)) -> AnalysisRead:
    analysis = session.get(AnalysisRun, analysis_id)
    if not analysis:
        raise HTTPException(status_code=404, detail="Analysis not found")
    return analysis
