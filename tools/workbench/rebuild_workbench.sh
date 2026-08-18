#!/usr/bin/env bash
# ============================================================
#  rebuild_workbench.sh — restores the full session rig in a
#  fresh Claude cloud session, and makes every piece reachable
#  from ANY directory (see link-global.sh).
#
#  Rebuilds: ScrapeGraphAI (all extras) + local LLM serving
#  + a 15-repo trading & agent-tool fleet, each in its own venv.
#  Roughly 15-25 minutes on a cold container.
#
#  Usage:  bash tools/workbench/rebuild_workbench.sh
# ============================================================
set -uo pipefail
cd ~ || exit 1
PY=/usr/bin/python3.12
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATUS=/tmp/wbstatus
mkdir -p "$STATUS"; rm -f "$STATUS"/*.status

step() { echo -e "\n=== $1 ==="; }
mark() { echo "$2" > "$STATUS/$1.status"; }        # survives subshells
failed_list() { grep -l FAIL "$STATUS"/*.status 2>/dev/null \
                  | sed 's#.*/##; s#\.status$##' | tr '\n' ' '; }

# ---------- 0. Toolchain the later steps depend on ----------
step "Prerequisites"
# certutil is needed by the Chromium CA step; without it that step
# silently does nothing, so install it up front.
if ! command -v certutil >/dev/null; then
  apt-get update -q >/dev/null 2>&1
  apt-get install -y -q libnss3-tools >/dev/null 2>&1
fi
command -v certutil >/dev/null && echo "certutil present" || echo "WARN: certutil unavailable; CA trust will be skipped"

# ---------- 1. Clone the fleet ----------
step "Cloning repos"
for r in ScrapeGraphAI/Scrapegraph-ai freqtrade/freqtrade TauricResearch/TradingAgents \
         Polymarket/py-sdk polakowo/vectorbt mementum/backtrader hummingbot/hummingbot \
         ccxt/ccxt nautechsystems/nautilus_trader Lumiwealth/lumibot \
         headroomlabs-ai/headroom Graphify-Labs/graphify getagentseal/codeburn \
         DietrichGebert/ponytail thedotmack/claude-mem Panniantong/agent-reach; do
  d=$(basename "$r"); [ -d "$d" ] || git clone --depth 1 -q "https://github.com/$r.git" "$d" &
done; wait

# ---------- 2. ScrapeGraphAI from source, all extras ----------
step "ScrapeGraphAI"
( cd Scrapegraph-ai && uv sync --all-extras --python $PY ) \
  && mark scrapegraphai OK || mark scrapegraphai FAIL

# ---------- 3. Playwright: bridge the browser revision gap ----------
# The image ships one chromium revision; the pinned playwright wants
# another. Link the whole browser directory (not just the binary) so
# the .pak/.so resources sitting beside it still resolve.
step "Playwright browser bridge"
WANTED=$(Scrapegraph-ai/.venv/bin/python - <<'PYEOF' 2>/dev/null
from playwright.sync_api import sync_playwright
with sync_playwright() as p:
    print(p.chromium.executable_path)
PYEOF
)
WREV=$(echo "$WANTED" | grep -o 'chromium[_a-z]*-[0-9]*' | grep -o '[0-9]*' | head -1)
for kind in chromium chromium_headless_shell; do
  SRC=$(ls -d /opt/pw-browsers/${kind}-[0-9]* 2>/dev/null | head -1)
  [ -n "$SRC" ] && [ -n "$WREV" ] || continue
  IREV=${SRC##*-}
  [ "$IREV" = "$WREV" ] && continue
  inner=$(ls -d "$SRC"/chrome-* 2>/dev/null | head -1); [ -n "$inner" ] || continue
  DEST=/opt/pw-browsers/${kind}-${WREV}
  rm -rf "$DEST"; mkdir -p "$DEST"
  if [ "$kind" = chromium ]; then
    ln -sfn "$inner" "$DEST/chrome-linux64"
  else
    mkdir -p "$DEST/chrome-headless-shell-linux64"
    for f in "$inner"/*; do ln -sfn "$f" "$DEST/chrome-headless-shell-linux64/$(basename "$f")"; done
    ln -sfn "$inner/headless_shell" "$DEST/chrome-headless-shell-linux64/chrome-headless-shell"
  fi
  touch "$DEST/INSTALLATION_COMPLETE" "$DEST/DEPENDENCIES_VALIDATED"
  echo "bridged $kind $IREV -> $WREV"
done

# ---------- 4. Chromium trust for sandbox TLS interception ----------
step "Chromium CA trust"
python3 - <<'PYEOF'
import re, subprocess, os, shutil
if not shutil.which('certutil'):
    raise SystemExit('certutil missing; skipped')
try:
    bundle = open('/root/.ccr/ca-bundle.crt').read()
except FileNotFoundError:
    raise SystemExit(0)
certs = re.findall(r'-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----', bundle, re.S)
n = 0
for c in certs:
    p = subprocess.run(['openssl','x509','-noout','-subject'], input=c, capture_output=True, text=True)
    if 'Anthropic' in p.stdout:
        open(f'/tmp/anth-ca-{n}.pem','w').write(c+'\n'); n += 1
db = os.path.expanduser('~/.pki/nssdb')
os.makedirs(db, exist_ok=True)
for i in range(n):
    subprocess.run(['certutil','-d','sql:'+db,'-A','-t','C,,',
                    '-n',f'anthropic-egress-{i}','-i',f'/tmp/anth-ca-{i}.pem'],
                   stdin=subprocess.DEVNULL, timeout=30)
print(f'trusted {n} sandbox CAs in NSS')
PYEOF

# ---------- 5. Offline tiktoken cache (hash-verified mirror) ----------
step "tiktoken offline cache"
mkdir -p /opt/tiktoken-cache
rm -rf /tmp/kitoken
git clone --depth 1 -q https://github.com/Systemcluster/kitoken.git /tmp/kitoken 2>/dev/null
python3 - <<'PYEOF'
import hashlib, shutil
want = {
 "cl100k_base": ("223921b76ee99bde995b7ff738513eef100fb51d18c93597a113bcffe865b2a7",
   "https://openaipublic.blob.core.windows.net/encodings/cl100k_base.tiktoken"),
 "o200k_base": ("446a9538cb6c348e3516120d7c08b09f57c36495e2acfffe59a5bf8b0cfb1a2d",
   "https://openaipublic.blob.core.windows.net/encodings/o200k_base.tiktoken"),
}
for name,(h,url) in want.items():
    src = f"/tmp/kitoken/tests/models/tiktoken/{name}.tiktoken"
    try: data = open(src,'rb').read()
    except FileNotFoundError: print("missing", name); continue
    got = hashlib.sha256(data).hexdigest()
    if got != h:
        print(f"HASH MISMATCH {name} -- refusing to cache"); continue
    shutil.copy(src, "/opt/tiktoken-cache/" + hashlib.sha1(url.encode()).hexdigest())
    print("cached", name)
PYEOF

# ---------- 6. Local LLM: llama.cpp + pip-shipped SmolLM2 ----------
step "Local LLM (llama-cpp-python + llm-smollm2)"
uv pip install --python Scrapegraph-ai/.venv/bin/python "llama-cpp-python[server]" llm-smollm2 \
  && mark local-llm OK || mark local-llm FAIL

# ---------- 7. Trading + agent repos, isolated venvs ----------
step "Repo fleet venvs"
install_venv() {  # dir, pip-spec...
  local d=$1; shift
  if uv venv "$d/.venv" --python $PY -q && uv pip install --python "$d/.venv/bin/python" -q "$@"; then
    echo "OK $d"; mark "$d" OK
  else
    echo "FAIL $d"; mark "$d" FAIL
  fi
}
install_venv backtrader backtrader &
install_venv ccxt ccxt &
install_venv lumibot lumibot &
install_venv py-sdk -e ./py-sdk &
install_venv graphify "graphifyy[mcp]" &
install_venv headroom "headroom-ai[all]" &
wait
install_venv vectorbt vectorbt &
install_venv freqtrade freqtrade &
install_venv nautilus_trader nautilus_trader &
install_venv agent-reach -e ./agent-reach &
wait
install_venv hummingbot hummingbot &
( uv venv TradingAgents/.venv --python $PY -q && \
  ( uv pip install --python TradingAgents/.venv/bin/python -q -e ./TradingAgents || \
    uv pip install --python TradingAgents/.venv/bin/python -q -r TradingAgents/requirements.txt ) \
  && { echo "OK TradingAgents"; mark TradingAgents OK; } \
  || { echo "FAIL TradingAgents"; mark TradingAgents FAIL; } ) &
wait

# ---------- 8. npm global tools ----------
step "npm tools"
npm install -g codeburn @dietrichgebert/ponytail claude-mem >/dev/null 2>&1 \
  && mark npm-tools OK || mark npm-tools FAIL

# ---------- 9. Global access layer ----------
step "Global access (shims + env)"
bash "$HERE/link-global.sh"

# ---------- 10. Local LLM launcher ----------
step "Local LLM launcher"
bash "$HERE/make-llm-launcher.sh" 2>/dev/null || echo "launcher helper not found; skipped"

# ---------- 11. Verify ----------
step "Verification"
workbench --check || true

echo
F=$(failed_list)
if [ -z "$F" ]; then echo "Workbench fully rebuilt."; else echo "Rebuilt with issues: $F"; fi
echo "Index of everything installed:  workbench"
echo "Start the local LLM:            start-local-llm"
