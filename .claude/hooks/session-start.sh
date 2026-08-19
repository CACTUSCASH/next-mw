#!/bin/bash
# SessionStart hook: get this container ready to work.
#  1. install next-mw's own dependencies (build + typecheck need them)
#  2. restore the workbench global-access layer if its venvs are present
# Idempotent and non-interactive.
set -euo pipefail

cd "$CLAUDE_PROJECT_DIR"

# ---- 1. project dependencies ----
if [ -f package.json ]; then
  npm install --no-audit --no-fund
fi

# ---- 2. workbench global access ----
# The venvs live in $HOME, which is rebuilt with the container. When they
# are present, relinking the shims takes a couple of seconds and makes every
# component reachable from any directory. When they are absent we only
# print how to restore them: a full rebuild is ~20 min and ~26 GB, so it
# is opt-in rather than something every session pays for.
if [ -x "$HOME/Scrapegraph-ai/.venv/bin/python" ]; then
  bash "$CLAUDE_PROJECT_DIR/tools/workbench/link-global.sh" >/dev/null 2>&1 || true
  bash "$CLAUDE_PROJECT_DIR/tools/workbench/make-llm-launcher.sh" >/dev/null 2>&1 || true
  echo "workbench: global shims restored (run 'workbench' for the index)"
elif [ "${WORKBENCH_AUTO_REBUILD:-0}" = "1" ]; then
  echo "workbench: WORKBENCH_AUTO_REBUILD=1, running full rebuild (~20 min)"
  bash "$CLAUDE_PROJECT_DIR/tools/workbench/rebuild_workbench.sh" || true
else
  echo "workbench: not installed in this container."
  echo "           restore with: bash tools/workbench/rebuild_workbench.sh"
  echo "           (or set WORKBENCH_AUTO_REBUILD=1 to rebuild automatically)"
fi

# ---- 3. shared env for this session ----
if [ -n "${CLAUDE_ENV_FILE:-}" ]; then
  {
    echo 'export PLAYWRIGHT_BROWSERS_PATH=/opt/pw-browsers'
    echo 'export TIKTOKEN_CACHE_DIR=/opt/tiktoken-cache'
    echo 'export PATH="$HOME/.local/bin:$PATH"'
  } >> "$CLAUDE_ENV_FILE"
fi
