#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="/Users/astudentx/Documents/01.Work/01.Analysis/01wyc_251128_ClassAnalysis/Visualization"
REMOTE_URL="https://github.com/Astudentx/StuEvaluat"
BRANCH="${1:-main}"
MESSAGE="${2:-chore: update StuEvaluat}" 

cd "$REPO_DIR"

git add .
git status

git commit -m "$MESSAGE" || echo "Nothing to commit"

git push "$REMOTE_URL" "$BRANCH"
