#!/usr/bin/env bash
# Recommended serving configuration for Qwen4-35B-A3B on the DGX Spark.
#
#   MODE=mtp   (default) MTP-2 with the Q4 output head. Best measured on
#              prose and mixed use: 34.2 t/s on Promessi at 34.8K context,
#              42.99 t/s on a short prose prompt.
#   MODE=code            DFlash2 Q8 with the cumulative cutoff at 0.30.
#              Best measured on code: 96.04 t/s single-stream, 4.69 s per
#              HumanEval problem.
#
# Both modes use the Q8_0 target, q8_0 K and V, the native 1,048,576
# context, three unified slots and PLE on the CPU.
set -euo pipefail

MODE="${MODE:-mtp}"
PORT="${PORT:-8000}"
BASE="$HOME/qwen4-fp8-llamacpp"

if ss -ltn "sport = :$PORT" 2>/dev/null | grep -q LISTEN; then
    echo "port $PORT is already in use. Stop the running server first:"
    echo "  pkill -TERM -f llama-server"
    exit 1
fi

case "$MODE" in
    mtp)
        export DRAFT="${DRAFT:-$HOME/models/qwen4-recipe/MTP/mtp-Qwen4-35B-A3B-q4K-head.gguf}"
        export NMAX="${NMAX:-2}"
        export PMIN="${PMIN:-0.3}"
        echo "MODE=mtp: MTP-2, Q4 output head, port $PORT"
        exec "$BASE/start-q8-mtp2.sh"
        ;;
    code)
        export DRAFT="${DRAFT:-$HOME/models/qwen4-dflash2/qwen4-35b-a3b-dflash2-llamacpp.gguf}"
        export NMAX="${NMAX:-7}"
        export PMIN="${PMIN:-0.5}"
        export Q4_DFLASH_P_CUM_MIN="${Q4_DFLASH_P_CUM_MIN:-0.30}"
        echo "MODE=code: DFlash2 Q8, cumulative cutoff $Q4_DFLASH_P_CUM_MIN, port $PORT"
        exec "$BASE/start-q8-dflash2.sh"
        ;;
    *)
        echo "unknown MODE=$MODE; use mtp or code" >&2
        exit 1
        ;;
esac
