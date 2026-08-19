#!/usr/bin/env bash
# ============================================================
#  link-global.sh — makes every workbench component reachable
#  from ANY directory, in interactive and non-interactive
#  (tool-invoked) shells alike.
#
#  Strategy:
#    * shims land in ~/.local/bin, which is already first on
#      PATH, so no shell config is needed for them to work.
#    * each shim bakes in the env it needs, so it behaves the
#      same whether or not any profile was sourced.
#    * /etc/profile.d/workbench.sh exports the shared env for
#      ad-hoc use. (~/.bashrc is NOT relied on: it returns
#      early on `[ -z "$PS1" ]`, so it never applies to the
#      non-interactive shells that tools run in.)
#
#  Naming policy — deliberately conservative:
#    * every component always gets `wb-<slug>` (its python)
#      and `wb-<slug>-<cmd>` for each console script it ships.
#    * a BARE global name (e.g. `freqtrade`) is only created
#      when the command identifies the component itself. Generic
#      dependency CLIs (openai, uvicorn, flask, mcp, ipython...)
#      are left namespaced so they never shadow system tools or
#      each other.
#
#  Idempotent: re-running rebuilds all shims from scratch.
# ============================================================
set -uo pipefail

WB_HOME="${WB_HOME:-$HOME}"
BIN="$HOME/.local/bin"
MANIFEST="$WB_HOME/.workbench-manifest"
MARK="workbench-global-shim"
mkdir -p "$BIN"

# repo dir : import name : extra commands allowed a bare global name
COMPONENTS="
Scrapegraph-ai:scrapegraphai:
freqtrade:freqtrade:
TradingAgents:tradingagents:
py-sdk:polymarket:
vectorbt:vectorbt:
backtrader:backtrader:btrun
hummingbot:hummingbot:
ccxt:ccxt:
nautilus_trader:nautilus_trader:
lumibot:lumibot:
headroom:headroom:
graphify:graphify:
agent-reach:agent_reach:
"

# venv plumbing that is never worth a shim at all
DENY="activate activate.bat activate.csh activate.fish activate.nu activate.ps1 activate_this.py
deactivate.bat pydoc.bat python python3 python3.12 pip pip3 pip3.12 wheel easy_install
easy_install-3.12 pip-3.12 uv uvx"

is_denied() { case " $DENY " in *" $1 "*) return 0;; esac; return 1; }

# Names already given a bare global by an earlier component (first wins).
CLAIMED=" "

emit_shim() {  # $1=shim path, $2=target executable
  cat > "$1" <<SHIM
#!/usr/bin/env bash
# $MARK
export PLAYWRIGHT_BROWSERS_PATH="\${PLAYWRIGHT_BROWSERS_PATH:-/opt/pw-browsers}"
export TIKTOKEN_CACHE_DIR="\${TIKTOKEN_CACHE_DIR:-/opt/tiktoken-cache}"
exec "$2" "\$@"
SHIM
  chmod +x "$1"
}

# Wipe only shims we generated; leave the base image's tools alone.
grep -ls "$MARK" "$BIN"/* 2>/dev/null | xargs -r rm -f

: > "$MANIFEST"
bare=0; ns=0

for entry in $COMPONENTS; do
  d=$(echo "$entry" | cut -d: -f1)
  imp=$(echo "$entry" | cut -d: -f2)
  extra=$(echo "$entry" | cut -d: -f3 | tr ',' ' ')
  vpy="$WB_HOME/$d/.venv/bin/python"
  [ -x "$vpy" ] || { echo "skip (no venv): $d"; continue; }

  slug=$(echo "$d" | tr '[:upper:]' '[:lower:]')

  emit_shim "$BIN/wb-$slug" "$vpy"
  cat > "$BIN/wb-$slug-pip" <<PIPSHIM
#!/usr/bin/env bash
# $MARK
exec uv pip install --python "$vpy" "\$@"
PIPSHIM
  chmod +x "$BIN/wb-$slug-pip"

  cmds=""
  for exe in "$WB_HOME/$d/.venv/bin/"*; do
    [ -f "$exe" ] && [ -x "$exe" ] || continue
    n=$(basename "$exe")
    is_denied "$n" && continue
    case "$n" in *.py|*.bat|*.ps1|*.fish|*.csh|*.nu|Activate*) continue;; esac

    emit_shim "$BIN/wb-$slug-$n" "$exe"
    ns=$((ns+1))

    # Does this command identify the component itself?
    want_bare=no
    [ "$n" = "$slug" ] && want_bare=yes
    case "$n" in "$slug"-*) want_bare=yes;; esac
    for e in $extra; do [ "$n" = "$e" ] && want_bare=yes; done

    [ "$want_bare" = yes ] || continue
    # never clobber an earlier component or a base-image tool
    case "$CLAIMED" in *" $n "*) continue;; esac
    p=$(command -v "$n" 2>/dev/null)
    if [ -n "$p" ] && [ "$p" != "$BIN/$n" ]; then continue; fi

    emit_shim "$BIN/$n" "$exe"
    CLAIMED="$CLAIMED$n "
    bare=$((bare+1))
    cmds="$cmds $n"
  done

  echo "$d|$imp|$WB_HOME/$d/.venv|wb-$slug|$cmds" >> "$MANIFEST"
done

# ---- shared env for ad-hoc shells (login shells read profile.d) ----
cat > /etc/profile.d/workbench.sh <<'ENVSH'
# workbench shared environment
export PLAYWRIGHT_BROWSERS_PATH=/opt/pw-browsers
export TIKTOKEN_CACHE_DIR=/opt/tiktoken-cache
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) PATH="$HOME/.local/bin:$PATH"; export PATH;; esac
ENVSH
chmod +x /etc/profile.d/workbench.sh

# ---- cover interactive bash too, above its non-interactive early return ----
if ! grep -q 'workbench shared environment' "$HOME/.bashrc" 2>/dev/null; then
  printf '%s\n' '# workbench shared environment' '. /etc/profile.d/workbench.sh' \
    | cat - "$HOME/.bashrc" > "$HOME/.bashrc.new" && mv "$HOME/.bashrc.new" "$HOME/.bashrc"
fi

# ---- `workbench` index command ----
cat > "$BIN/workbench" <<'IDX'
#!/usr/bin/env bash
# workbench-global-shim
# workbench — list every installed component and how to reach it
M="${WB_HOME:-$HOME}/.workbench-manifest"
[ -f "$M" ] || { echo "no workbench manifest; run rebuild_workbench.sh"; exit 1; }
if [ "${1:-}" = "--check" ]; then
  rc=0
  while IFS='|' read -r d imp venv py cmds; do
    [ -n "$d" ] || continue
    if timeout 300 "$venv/bin/python" -c "import $imp" 2>/dev/null; then
      printf 'ok      %-16s (%s)\n' "$d" "$imp"
    else
      printf 'BROKEN  %-16s (import %s failed)\n' "$d" "$imp"; rc=1
    fi
  done < "$M"
  exit $rc
fi
printf '%-16s %-22s %s\n' COMPONENT PYTHON 'BARE COMMANDS'
printf '%-16s %-22s %s\n' --------- ------ -------------
while IFS='|' read -r d imp venv py cmds; do
  [ -n "$d" ] || continue
  printf '%-16s %-22s %s\n' "$d" "$py" "${cmds:-—}"
done < "$M"
cat <<'TIP'

  wb-<component>              that component's python, from any directory
  wb-<component>-<cmd>        any console script it ships (never shadows system tools)
  workbench --check           import-verify every component
TIP
IDX
chmod +x "$BIN/workbench"

echo "bare globals: $bare   namespaced shims: $ns"
echo "manifest: $MANIFEST"
