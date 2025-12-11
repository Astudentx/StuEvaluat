# StuEvaluat / 学生成绩分析系统

StuEvaluat 旨在将 **R 的统计分析与可视化能力** 和 **Python 的数据服务 / API** 结合，快速产出面向班级的成绩洞察、图表和建议。本仓库包含一套可独立运行的 R 分析脚本、FastAPI 服务以及一个命令行工具，便于离线生成报告或上线部署。

StuEvaluat combines **R-based statistics & visualization** with a **Python ingestion/API layer**, delivering ready-to-share class insights, plots, and recommendations. It ships with standalone R scripts, a FastAPI app, and a CLI tool for offline or service deployments.

## 项目结构 / Project Structure

```
01.rawdata/         # 原始 Excel/CSV 数据
02.datasave/        # SQLite 数据库、缓存元数据
03.figure/          # R 生成的图表 PDF/PNG
04.table/           # 导出的分析表格 CSV
05.mainfigure/      # 预留主图输出（可选）
pyapp/              # FastAPI + SQLModel 后端
rlib/               # R 分析脚本与配置 (Analysis.R / Analysis.bak.R)
StuEvaluat.py       # 命令行入口，串联 Python 与 R
requirements.txt    # Python 依赖
Visualization.Rproj # RStudio 项目文件
```

## 环境准备 / Requirements

1. Python 3.10+ (建议使用虚拟环境)；安装依赖：`pip install -r requirements.txt`
2. R 4.2+，并安装 `rlib/Analysis.R` 开头列出的所有 R 包
3. 在 macOS/Linux 可通过 `Rscript`、`python3` 直接运行；Windows 需在 PowerShell 或 WSL 中执行

## 快速开始 / Quick Start

### CLI：一次性分析与报告导出

```bash
# 1. 进入项目根目录
cd /Users/astudentx/Documents/01.Work/01.Analysis/01wyc_251128_ClassAnalysis/Visualization

# 2. 运行 StuEvaluat CLI
python3 StuEvaluat.py \
  -i /Users/astudentx/Documents/01.Work/01.Analysis/01wyc_251128_ClassAnalysis/Visualization/01.rawdata \
  -o /Users/astudentx/Documents/01.Work/01.Analysis/01wyc_251128_ClassAnalysis/Visualization/output_bundle
```

- `-i/--input`：包含语文/数学原始文件的文件夹，或配合 `--chinese-file/--math-file` 指定单个文件
- `-o/--output`：导出目录；脚本会复制生成的 PDF、CSV 并创建 `analysis_report.md`

### API：Online 服务

```bash
# 启动 FastAPI
uvicorn pyapp.main:app --reload

# 上传语文/数学成绩
curl -F "subject=chinese" -F "file=@01.rawdata/2024二年级录分表-chinese.xlsx" http://127.0.0.1:8000/datasets
curl -F "subject=math" -F "file=@01.rawdata/2025二年级录分表-math.xlsx" http://127.0.0.1:8000/datasets

# 触发分析
curl -X POST http://127.0.0.1:8000/analyses
```

所有生成物将持续保存在 `03.figure`、`04.table` 与 `02.datasave/analysis_metadata.json` 中，便于 API 或下游系统引用。

### R 脚本单独运行 / Run R Script Only

```bash
Rscript rlib/Analysis.R --config rlib/analysis_config.yml \
  --chinese 01.rawdata/2024二年级录分表-chinese.xlsx \
  --math 01.rawdata/2025二年级录分表-math.xlsx
```

## 关键特性 / Key Features

- 班级/学科多维统计：平均分、方差、优分率、待提升学生占比
- 分布可视化：箱线+散点、层级饼图、语数相关性
- 自动建议：依据班级均分区间输出语文/数学提升策略
- FastAPI + SQLModel：支持上传数据、触发分析、查看历史
- CLI 一键导出完整图表与 Markdown 报告

## Git 提交 / Git Tips

常用推送流程：

```bash
cd /Users/astudentx/Documents/01.Work/01.Analysis/01wyc_251128_ClassAnalysis/Visualization

git status                                   # 查看变动
git add .                                     # 或按需添加文件
git commit -m "feat: integrate StuEvaluat CLI"
git push origin <your-branch>
```

如需一条命令快速提交，可创建脚本 `scripts/git-push.sh`：

```bash
#!/usr/bin/env bash
set -euo pipefail
BRANCH="${1:-main}"
MESSAGE="${2:-chore: update}" 

git add -A
git commit -m "$MESSAGE"
git push origin "$BRANCH"
```

使用示例：`scripts/git-push.sh feature/cli "feat: add StuEvaluat CLI"`

---

欢迎根据学校或地区的指标调整 R 函数与 Python API：例如增加科目、定制筛查区间、改写建议文案。若有新需求，可在 `rlib/Analysis.R` 中添加函数，再由 `StuEvaluat.py` 或 FastAPI 调用。
