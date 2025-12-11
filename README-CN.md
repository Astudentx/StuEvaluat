# StuEvaluat / 学生成绩分析系统

English documentation: `README.md`.

StuEvaluat 将 **R 的统计分析与可视化** 与 **Python 的数据接入 + API 能力** 结合，快速生成班级成绩洞察、图表与建议。仓库包含可直接运行的 R 脚本、FastAPI 服务以及命令行工具，支持离线生成报告或部署为在线服务。

## 目录结构

```
01.rawdata/         # 原始 Excel/CSV 成绩文件
02.datasave/        # SQLite 数据库与缓存元数据
03.figure/          # R 生成的图表（PDF/PNG）
04.table/           # 导出的分析表（CSV）
05.mainfigure/      # 预留主图目录（可选）
pyapp/              # FastAPI + SQLModel 后端
rlib/               # R 脚本（Analysis.R, Analysis.bak.R, originalAnalysis.R）
StuEvaluat.py       # 命令行入口，用于批量分析
requirements.txt    # Python 依赖
Visualization.Rproj # RStudio 项目文件
```

## 环境准备

1. Python 3.10+，建议启用 virtualenv：`pip install -r requirements.txt`
2. R 4.2+，并安装 `rlib/Analysis.R` 文件开头列出的所有包
3. macOS/Linux 可直接使用 `python3` 与 `Rscript`；Windows 推荐 PowerShell 或 WSL

## CLI 使用示例

```bash
cd /Users/astudentx/Documents/01.Work/01.Analysis/01wyc_251128_ClassAnalysis/Visualization
python3 StuEvaluat.py \
  -i /Users/astudentx/Documents/01.Work/01.Analysis/01wyc_251128_ClassAnalysis/Visualization/01.rawdata \
  -o /Users/astudentx/Documents/01.Work/01.Analysis/01wyc_251128_ClassAnalysis/Visualization/output_bundle
```

- `-i/--input`：包含语文/数学成绩的目录，或搭配 `--chinese-file`、`--math-file` 指定单个文件
- `-o/--output`：导出目录；脚本会复制 R 生成的图表、表格，并产出 `analysis_report.md`

## FastAPI 在线服务

```bash
uvicorn pyapp.main:app --reload
curl -F "subject=chinese" -F "file=@01.rawdata/2024二年级录分表-chinese.xlsx" http://127.0.0.1:8000/datasets
curl -F "subject=math" -F "file=@01.rawdata/2025二年级录分表-math.xlsx" http://127.0.0.1:8000/datasets
curl -X POST http://127.0.0.1:8000/analyses
```

## 单独运行 R 脚本

```bash
Rscript rlib/Analysis.R --config rlib/analysis_config.yml \
  --chinese 01.rawdata/2024二年级录分表-chinese.xlsx \
  --math 01.rawdata/2025二年级录分表-math.xlsx
```

## 功能亮点

- 按班级/学科输出：平均分、标准差、优分率、待提升率等
- 图表：箱线 + 散点、分层饼图、语数相关性
- 自动建议：根据班级均分生成语文/数学提优策略
- FastAPI：上传成绩、触发分析、查询历史记录
- CLI：一次性导出所有 PDF/CSV + Markdown 报告

## Git 提交

```bash
cd /Users/astudentx/Documents/01.Work/01.Analysis/01wyc_251128_ClassAnalysis/Visualization
./git.sh main "feat: 初始化运行"            # 推送到 GitHub 指定仓库
scripts/git-push.sh main "feat: 初始化运行" # 或使用自定义分支
```

根据实际教学场景，欢迎自定义科目、分层区间或建议文案。修改 R 函数后即可被 CLI 与 API 共用。
