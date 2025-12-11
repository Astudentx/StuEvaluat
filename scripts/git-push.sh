#!/usr/bin/env bash
set -euo pipefail

BRANCH="${1:-main}"
MESSAGE="${2:-chore: update StuEvaluat project}"

cd /Users/astudentx/Documents/01.Work/01.Analysis/01wyc_251128_ClassAnalysis/Visualization

git add -A
git status

git commit -m "$MESSAGE" || echo "Nothing to commit"

git push origin "$BRANCH"
