#!/usr/bin/env bash
# Creates ~/start_local_llm.sh and a global `start-local-llm` command.
# The original rebuild script pointed at start_local_llm.sh but never
# generated it, so this fills that gap.
set -uo pipefail
VENV="$HOME/Scrapegraph-ai/.venv"
BIN="$HOME/.local/bin"
mkdir -p "$BIN"

cat > "$HOME/start_local_llm.sh" <<'LLM'
#!/usr/bin/env bash
# Serve the pip-shipped SmolLM2 over an OpenAI-compatible API.
#   start-local-llm [--port 8080] [--model /path/to.gguf]
set -uo pipefail
VENV="$HOME/Scrapegraph-ai/.venv"
PORT=8080
MODEL=$("$VENV/bin/python" -c "import llm_smollm2,os,glob;d=os.path.dirname(llm_smollm2.__file__);print(next(iter(glob.glob(d+'/*.gguf')),''))" 2>/dev/null)
while [ $# -gt 0 ]; do
  case "$1" in
    --port)  PORT=$2; shift 2;;
    --model) MODEL=$2; shift 2;;
    *) echo "unknown arg: $1"; exit 2;;
  esac
done
[ -n "$MODEL" ] && [ -f "$MODEL" ] || { echo "no GGUF found; is llm-smollm2 installed?"; exit 1; }
echo "serving $(basename "$MODEL") on http://127.0.0.1:$PORT/v1"
exec "$VENV/bin/python" -m llama_cpp.server --model "$MODEL" --host 127.0.0.1 --port "$PORT"
LLM
chmod +x "$HOME/start_local_llm.sh"

cat > "$BIN/start-local-llm" <<'SHIM'
#!/usr/bin/env bash
# workbench-global-shim
exec "$HOME/start_local_llm.sh" "$@"
SHIM
chmod +x "$BIN/start-local-llm"
echo "created ~/start_local_llm.sh and global 'start-local-llm'"
