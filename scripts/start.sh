#!/usr/bin/env bash
# Start Qwen4-35B-A3B on the DGX Spark.
#
# Usage: start.sh [mode] [--port N]
#
# Modes:
#   code        DFlash2 Q8 drafter, cumulative cutoff 0.30, n_max 7, p_min 0.5.
#               Best coding speed: 96.04 t/s, 4.69 s per HumanEval problem.
#               This is the default.
#   prose       MTP-2 with the Q4 output head, n_max 2, p_min 0.3.
#               Best prose: 42.99 t/s short prompt, 34.2 at 34.8K context.
#   mtp-q8      MTP-2 with the Q8 output head, n_max 2, p_min 0.3.
#   none        Target only, no speculative decoding, for a speed baseline.
#
# Stop any running server first:  pkill -TERM -f llama-server
set -euo pipefail

MODE="code"
PORT="8000"

usage() {
    awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"
}

while [ $# -gt 0 ]; do
    case "$1" in
        code|--code)       MODE="code" ;;
        prose|--prose)     MODE="prose" ;;
        mtp-q8|--mtp-q8)   MODE="mtp-q8" ;;
        none|--none)       MODE="none" ;;
        --port)            PORT="${2:?--port needs a number}"; shift ;;
        -h|--help)         usage; exit 0 ;;
        *)                 echo "unknown option: $1" >&2; usage; exit 2 ;;
    esac
    shift
done

if ss -ltn "sport = :$PORT" 2>/dev/null | grep -q LISTEN; then
    echo "port $PORT is in use; stop the running server first:"
    echo "  pkill -TERM -f llama-server"
    exit 1
fi

export PORT

case "$MODE" in
    code)
        export DRAFT="$HOME/models/qwen4-dflash2/qwen4-35b-a3b-dflash2-llamacpp.gguf"
        export NMAX=7
        export PMIN=0.5
        export Q4_DFLASH_P_CUM_MIN=0.30
        echo "starting DFlash2 Q8 on port $PORT"
        exec "$HOME/qwen4-fp8-llamacpp/start-q8-dflash2.sh"
        ;;
    prose)
        export DRAFT="$HOME/models/qwen4-recipe/MTP/mtp-Qwen4-35B-A3B-q4K-head.gguf"
        export NMAX=2
        export PMIN=0.3
        echo "starting MTP-2 Q4 on port $PORT"
        exec "$HOME/qwen4-fp8-llamacpp/start-q8-mtp2.sh"
        ;;
    mtp-q8)
        export DRAFT="$HOME/models/qwen4-recipe/MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf"
        export NMAX=2
        export PMIN=0.3
        echo "starting MTP-2 Q8 on port $PORT"
        exec "$HOME/qwen4-fp8-llamacpp/start-q8-mtp2.sh"
        ;;
    none)
        echo "starting target-only on port $PORT"
        exec "$HOME/qwen4-fp8-llamacpp/start-q8-nospec.sh"
        ;;
esac
