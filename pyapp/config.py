from __future__ import annotations

from pathlib import Path
from pydantic import BaseModel


class Settings(BaseModel):
    """Centralized paths and R script info."""

    base_dir: Path = Path(__file__).resolve().parent.parent
    rawdata_dir: Path = base_dir / "01.rawdata"
    figures_dir: Path = base_dir / "03.figure"
    tables_dir: Path = base_dir / "04.table"
    cache_dir: Path = base_dir / "02.datasave"
    r_script: Path = base_dir / "rlib" / "Analysis.R"
    config_file: Path = base_dir / "rlib" / "analysis_config.yml"
    database_path: Path = cache_dir / "stu_evaluat.db"

    @property
    def database_url(self) -> str:
        return f"sqlite:///{self.database_path}"


settings = Settings()
