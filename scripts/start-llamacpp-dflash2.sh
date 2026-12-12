#!/usr/bin/env bash
# Serve Qwen4-35B-A3B Q8_0 with the Q8 DFlash2 draft on llama.cpp PR 33695.
# Target-specific flags (PLE offload, mmproj, chat template) may need to match
# your conversion; see RECIPE.md, Path A.
set -euo pipefail

BIN="${BIN:-$HOME/llama.cpp-pr33695/build/bin/llama-server}"
TARGET="${TARGET:-$HOME/models/Qwen4-35B-A3B-FP8-Q8_0.gguf}"
DRAFT="${DRAFT:-$HOME/models/qwen4-dflash2/qwen4-35b-a3b-dflash2-llamacpp.gguf}"
PORT="${PORT:-8000}"
CTX="${CTX:-1048576}"
NMAX="${NMAX:-7}"
PMIN="${PMIN:-0.5}"
SLOTS="${SLOTS:-3}"
MMPROJ="${MMPROJ:-}"

[ -x "$BIN" ] || { echo "missing llama-server: $BIN"; exit 1; }
[ -f "$TARGET" ] || { echo "missing target: $TARGET"; exit 1; }
[ -f "$DRAFT" ] || { echo "missing draft: $DRAFT"; exit 1; }

ARGS=(
    -m "$TARGET"
    --model-draft "$DRAFT"
    --spec-type draft-dflash2
    --spec-draft-n-max "$NMAX"
    --spec-draft-p-min "$PMIN"
    -c "$CTX"
    -ctk q8_0 -ctv q8_0
    -b 4096 -ub 2048
    -np "$SLOTS" --kv-unified
    -ngl 99
    --host 0.0.0.0 --port "$PORT"
)

if [ -n "$MMPROJ" ]; then
    ARGS+=(--mmproj "$MMPROJ")
fi

exec "$BIN" "${ARGS[@]}"
