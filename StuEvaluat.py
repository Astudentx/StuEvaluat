#!/usr/bin/env python3
"""StuEvaluat command-line orchestrator."""
from __future__ import annotations

import argparse
import json
import shutil
from pathlib import Path
from typing import Iterable, Tuple

import pandas as pd
import yaml

from pyapp.config import settings
from pyapp.database import init_db, session_scope
from pyapp.services import register_dataset_from_path, run_r_analysis


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        prog="StuEvaluat",
        description="Run the StuEvaluat R analytics pipeline from the command line.",
    )
    parser.add_argument(
        "-i",
        "--input",
        required=True,
        help="Path to a directory containing both chinese/math score files or explicit file path.",
    )
    parser.add_argument(
        "-o",
        "--output",
        required=True,
        help="Directory where figures, tables, and the analysis report will be exported.",
    )
    parser.add_argument(
        "--chinese-file",
        help="Explicit path to the chinese score file (defaults to auto-detect under --input).",
    )
    parser.add_argument(
        "--math-file",
        help="Explicit path to the math score file (defaults to auto-detect under --input).",
    )
    return parser.parse_args()


def load_default_filenames() -> Tuple[str, str]:
    if not settings.config_file.exists():
        return "2024二年级录分表-chinese.xlsx", "2025二年级录分表-math.xlsx"
    with settings.config_file.open("r", encoding="utf-8") as fh:
        cfg = yaml.safe_load(fh) or {}
    chinese = Path(cfg.get("input", {}).get("chinese", "2024二年级录分表-chinese.xlsx")).name
    math = Path(cfg.get("input", {}).get("math", "2025二年级录分表-math.xlsx")).name
    return chinese, math


def find_score_file(base_dir: Path, keywords: Iterable[str], fallback_name: str) -> Path:
    base_dir = Path(base_dir)
    if not base_dir.exists():
        raise FileNotFoundError(f"Input directory not found: {base_dir}")

    files = [p for p in base_dir.iterdir() if p.is_file()]
    for keyword in keywords:
        for file in files:
            if keyword.lower() in file.name.lower():
                return file
    fallback = base_dir / fallback_name
    if fallback.exists():
        return fallback
    raise FileNotFoundError(
        f"Could not locate file with keywords {keywords} in {base_dir}. Provide --chinese-file/--math-file."
    )


def copy_artifacts(artifacts, destination: Path) -> list[Tuple[str, Path]]:
    exported_paths: list[Tuple[str, Path]] = []
    destination.mkdir(parents=True, exist_ok=True)
    for name, src in artifacts:
        src_path = Path(src)
        if not src_path.is_absolute():
            src_path = settings.base_dir / src_path
        if not src_path.exists():
            continue
        dest_path = destination / src_path.name
        shutil.copyfile(src_path, dest_path)
        exported_paths.append((name, dest_path))
    return exported_paths


def normalize_artifacts(data) -> list[Tuple[str, str]]:
    if isinstance(data, dict):
        return list(data.items())
    if isinstance(data, list):
        return [(str(idx), item) for idx, item in enumerate(data)]
    return []


def build_report(output_dir: Path, metadata: dict, suggestions_path: Path | None,
                 figures: list[Tuple[str, Path]], tables: list[Tuple[str, Path]]) -> Path:
    output_dir.mkdir(parents=True, exist_ok=True)
    report_path = output_dir / "analysis_report.md"
    lines = ["# StuEvaluat 分析报告", ""]
    generated_at = metadata.get("generated_at")
    if generated_at:
        lines.append(f"- 生成时间：{generated_at}")
    inputs = metadata.get("inputs", {})
    if inputs:
        chinese = inputs.get("chinese") or inputs.get("input", {}).get("chinese")
        math = inputs.get("math") or inputs.get("input", {}).get("math")
        if chinese:
            lines.append(f"- 语文来源：`{chinese}`")
        if math:
            lines.append(f"- 数学来源：`{math}`")
    lines.append("")
    lines.append("## 导出图表")
    if figures:
        for _, path in figures:
            lines.append(f"- {path.name}")
    else:
        lines.append("- 未生成图表")
    lines.append("")
    lines.append("## 导出数据表")
    if tables:
        for _, path in tables:
            lines.append(f"- {path.name}")
    else:
        lines.append("- 未生成数据表")

    if suggestions_path and suggestions_path.exists():
        try:
            df = pd.read_csv(suggestions_path)
            lines.append("")
            lines.append("## 班级建议摘要")
            for _, row in df.head(5).iterrows():
                cls = row.get("class")
                suggestion = row.get("suggestion")
                lines.append(f"- {cls}: {suggestion}")
        except Exception as exc:  # noqa: BLE001
            lines.append("")
            lines.append(f"（建议摘要读取失败：{exc}）")

    report_path.write_text("\n".join(lines), encoding="utf-8")
    return report_path


def main() -> None:
    args = parse_args()
    chinese_default, math_default = load_default_filenames()

    input_path = Path(args.input)
    if args.chinese_file:
        chinese_path = Path(args.chinese_file)
    elif input_path.is_dir():
        chinese_path = find_score_file(input_path, ["chinese", "语文"], chinese_default)
    else:
        raise FileNotFoundError("Provide --chinese-file when --input is not a directory containing the chinese sheet.")

    if args.math_file:
        math_path = Path(args.math_file)
    elif input_path.is_dir():
        math_path = find_score_file(input_path, ["math", "数学"], math_default)
    else:
        raise FileNotFoundError("Provide --math-file when --input is not a directory containing the math sheet.")

    init_db()
    with session_scope() as session:
        chinese_dataset = register_dataset_from_path("chinese", chinese_path, session)
        math_dataset = register_dataset_from_path("math", math_path, session)
        analysis = run_r_analysis(
            session=session,
            chinese_dataset_id=chinese_dataset.id,
            math_dataset_id=math_dataset.id,
        )

        if analysis.status != "succeeded":
            raise RuntimeError(f"R analysis failed: {analysis.r_stderr}\n{analysis.r_stdout}")

        metadata = {}
        if analysis.metadata_path and Path(analysis.metadata_path).exists():
            metadata = json.loads(Path(analysis.metadata_path).read_text(encoding="utf-8"))

    outputs = metadata.get("outputs", {})
    figures_data = normalize_artifacts(outputs.get("figures"))
    tables_data = normalize_artifacts(outputs.get("tables"))

    output_root = Path(args.output)
    figures_out = copy_artifacts(figures_data, output_root / "figures")
    tables_out = copy_artifacts(tables_data, output_root / "tables")

    suggestions_path = None
    for name, dest in tables_out:
        if name == "suggestions":
            suggestions_path = dest
            break

    build_report(output_root, metadata, suggestions_path, figures_out, tables_out)
    print(f"StuEvaluat run completed. Artifacts exported to: {output_root}")


if __name__ == "__main__":
    main()
