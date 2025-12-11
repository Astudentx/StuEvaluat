# StuEvaluat Student Analytics

中文版本见 `README-CN.md`.

StuEvaluat merges R-based statistics/visualization with a Python ingestion + API layer to quickly produce actionable score insights, figures, and tables for each class.

## Project Layout

```
01.rawdata/         # Uploaded Excel/CSV score sheets
02.datasave/        # SQLite DB + cached metadata
03.figure/          # R-generated plots
04.table/           # Exported tables
05.mainfigure/      # Optional highlight figures
pyapp/              # FastAPI + SQLModel backend
rlib/               # R scripts (Analysis.R, originalAnalysis.R, Analysis.bak.R)
StuEvaluat.py       # CLI orchestrator
requirements.txt    # Python deps
Visualization.Rproj # RStudio project
```

## Requirements

1. Python 3.10+ with `pip install -r requirements.txt`
2. R 4.2+ plus the packages listed at the top of `rlib/Analysis.R`
3. macOS/Linux run via `python3` and `Rscript`; Windows via PowerShell or WSL

## CLI Workflow

```bash
cd /Users/astudentx/Documents/01.Work/01.Analysis/01wyc_251128_ClassAnalysis/Visualization
python3 StuEvaluat.py \
  -i /Users/astudentx/Documents/01.Work/01.Analysis/01wyc_251128_ClassAnalysis/Visualization/01.rawdata \
  -o /Users/astudentx/Documents/01.Work/01.Analysis/01wyc_251128_ClassAnalysis/Visualization/output_bundle
```

- `-i/--input`: folder containing the Chinese/Math workbooks (or pair with `--chinese-file` / `--math-file`)
- `-o/--output`: destination; PDFs, CSVs, and `analysis_report.md` will be copied there

## FastAPI Service

```bash
uvicorn pyapp.main:app --reload
curl -F "subject=chinese" -F "file=@01.rawdata/2024二年级录分表-chinese.xlsx" http://127.0.0.1:8000/datasets
curl -F "subject=math" -F "file=@01.rawdata/2025二年级录分表-math.xlsx" http://127.0.0.1:8000/datasets
curl -X POST http://127.0.0.1:8000/analyses
```

## R Script Only

```
Rscript rlib/Analysis.R --config rlib/analysis_config.yml \
  --chinese 01.rawdata/2024二年级录分表-chinese.xlsx \
  --math 01.rawdata/2025二年级录分表-math.xlsx
```

## Features

- Per-class averages, distributions, excellent/struggling rates
- Box/jitter plots, per-class pie facets, correlation charts
- Auto-generated class suggestions
- FastAPI endpoints for upload + job orchestration
- CLI export with Markdown report

## Git Workflow

```bash
cd /Users/astudentx/Documents/01.Work/01.Analysis/01wyc_251128_ClassAnalysis/Visualization
./git.sh main "feat: finalize StuEvaluat"            # push to GitHub via URL
scripts/git-push.sh main "feat: finalize StuEvaluat" # or standard git commands
```

Adapt the R functions or FastAPI schemas to add subjects, adjust thresholds, or customize recommendations.
