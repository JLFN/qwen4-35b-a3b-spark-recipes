#!/usr/bin/env bash
set -euo pipefail

# Qwen4-35B-A3B UD-IQ4_XS + DFlash2 Q8 drafter on the RTX 4070 SUPER.
# Mirrors start-qwen4-mtp.sh: routed experts on the CPU with a GPU expert
# cache, the PLE engram read lazily, one slot, q8_0 K/V, 128K context.
# The build is llama.cpp PR 33695 with the cumulative draft cutoff.

BIN="${BIN:-/data/llama.cpp-jlfn/build/bin/llama-server}"
DIR="${DIR:-/app/qwen4-35b-unsloth}"
MODEL="$DIR/UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf"
PLE="$DIR/engram/Qwen4-35B-A3B-engram-IQ4_NL.gguf_file"
DRAFT="${DRAFT:-$DIR/DFLASH/qwen4-35b-a3b-dflash2-q8.gguf}"

CTX="${CTX:-131072}"
NMAX="${NMAX:-7}"        # block size 8, so 7 drafts
PMIN="${PMIN:-0.5}"
P_CUM="${P_CUM:-0.30}"   # cumulative draft cutoff; 0 disables
MOE_CACHE="${MOE_CACHE:-4608}" # MiB, reduced from 5056 to leave room for the drafter
NP="${NP:-1}"
THREADS="${THREADS:-16}" # CPU threads for the PLE gather and expert prep
CACHE_RAM="${CACHE_RAM:-16384}" # MiB of host RAM for prompt caches
VISION="${VISION:-1}"    # 1 = load the vision tower on the CPU
MMPROJ="${MMPROJ:-$DIR/mmproj-F16.gguf}"
# LPFchan multilingual fix: runtime LoRA on output.weight, applied to the
# quantized head in memory. It does not modify the GGUF on disk.
LORA="${LORA:-$DIR/LORA/qwen4-35b-a3b-multilingual-fix.gguf}"
PORT="${PORT:-8097}"
HOST="${HOST:-127.0.0.1}"
MODEL_ID="${MODEL_ID:-qwen4-35b-a3b-dflash}"

export Q4_DFLASH_P_CUM_MIN="$P_CUM"

VISION_ARGS=()
if [ "$VISION" = "1" ]; then
    VISION_ARGS=( -mm "$MMPROJ" --no-mmproj-offload )
fi

LORA_ARGS=()
if [ -f "$LORA" ]; then
    LORA_ARGS=( --lora "$LORA" )
fi

exec "$BIN" \
    -m "$MODEL" --ple "$PLE" \
    -md "$DRAFT" \
    --spec-type draft-dflash2 \
    --spec-draft-n-max "$NMAX" --spec-draft-p-min "$PMIN" \
    -c "$CTX" -ctk q8_0 -ctv q8_0 \
    -ngl 99 -cmoe --moe-cache-mib "$MOE_CACHE" \
    "${VISION_ARGS[@]}" \
    "${LORA_ARGS[@]}" \
    -ub 512 -t "$THREADS" --parallel "$NP" \
    -cram "$CACHE_RAM" \
    --host "$HOST" --port "$PORT" --alias "$MODEL_ID" \
    --jinja
