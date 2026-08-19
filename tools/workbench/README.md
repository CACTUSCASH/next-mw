# Workbench

Rebuilds the full session rig in a fresh Claude cloud container and makes every
piece reachable **from any directory**.

Contents: ScrapeGraphAI (all extras), a local LLM server (llama-cpp-python +
SmolLM2), and a 15-repo trading & agent-tool fleet, each in its own venv.

## Quick start

```bash
bash tools/workbench/rebuild_workbench.sh   # ~20 min, ~26 GB
workbench                                    # index of everything installed
workbench --check                            # import-verify every component
start-local-llm                              # OpenAI-compatible API on :8080
```

## How "from anywhere" works

Shims are generated into `~/.local/bin`, which is already first on `PATH`, so
they work in any directory with no shell configuration. Each shim also bakes in
the env it needs (`PLAYWRIGHT_BROWSERS_PATH`, `TIKTOKEN_CACHE_DIR`), so it
behaves identically whether or not a profile was sourced — this matters because
tool-invoked shells are non-interactive.

`/etc/profile.d/workbench.sh` exports the same variables for ad-hoc use.

### Naming policy

Dependency CLIs are deliberately **not** hoisted to bare global names. Each
component gets:

| form | example | meaning |
|---|---|---|
| `wb-<component>` | `wb-vectorbt` | that venv's python, from anywhere |
| `wb-<component>-<cmd>` | `wb-lumibot-uvicorn` | any console script it ships |
| bare name | `freqtrade` | only when the command *is* the component |

So `wb-vectorbt -c "import vectorbt"` works from any directory, while generic
names like `openai`, `flask`, `uvicorn`, and `mcp` are left alone rather than
being bound to whichever venv happened to be linked first.

## Files

- `rebuild_workbench.sh` — clones, builds every venv, runs the steps below
- `link-global.sh` — generates the shims and shared env (idempotent)
- `make-llm-launcher.sh` — creates `~/start_local_llm.sh` + `start-local-llm`

## Fixes over the original script

The original `rebuild_workbench.sh` worked but had a few things that silently
did nothing:

1. **`certutil` was never installed**, so the Chromium CA-trust step was a
   silent no-op. Prerequisites are now installed first.
2. **Env vars were appended to the end of `~/.bashrc`**, which returns early on
   `[ -z "$PS1" ]` — so they never reached non-interactive (tool) shells. They
   now go to `/etc/profile.d/` and are baked into each shim.
3. **The Playwright bridge only linked the bare binary** into a fresh directory,
   leaving it without the `.pak`/`.so` resources beside it, and only covered
   `chromium_headless_shell` while Playwright resolved to `chromium`. Both paths
   are now bridged by linking whole resource directories.
4. **`FAILED+=(...)` inside backgrounded functions** never propagated — array
   appends in a subshell are lost, so the final report could claim success.
   Status is now recorded via files.
5. **`~/start_local_llm.sh` was referenced but never created.** It is now
   generated, along with a global `start-local-llm`.
6. **`source .../activate` in `~/.bashrc`** made one venv's python the global
   `python` for every shell. Replaced with per-component shims.

## Persistence

`$HOME` is rebuilt with the container, so the venvs do not survive a new
session; this repo does. The SessionStart hook relinks the shims in seconds
when the venvs are present, and otherwise prints the restore command. Set
`WORKBENCH_AUTO_REBUILD=1` to have it run the full rebuild automatically.
