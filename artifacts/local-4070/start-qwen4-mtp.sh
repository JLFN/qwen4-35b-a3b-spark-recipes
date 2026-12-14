#!/usr/bin/env bash
set -euo pipefail

# Qwen4-35B-A3B UD-IQ4_XS (Unsloth, updated MTP) on llama.cpp build 13104.
#
# Target: maximum speed at 131072 context with q8_0 K/V while leaving about
# 1 GiB of the 12 GiB card free.
#   - routed experts (16.6 GiB) stay on the CPU through -cmoe, with as much
#     of them cached on the GPU as fits: MOE_CACHE is the main speed knob;
#   - token_embd and output stay on the GPU because they are touched on every
#     token; moving them off saves ~736 MiB of cache, not speed;
#   - one slot gets the whole context;
#   - the 11.5 GiB PLE table comes from the engram shard through --ple and
#     is read lazily from the memory map (default lazy-mode auto).
#   - MTP is the built-in blk.40 nextn head in the main GGUF, loaded only
#     because --spec-type draft-mtp is present. The standalone
#     MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf is a backup for older files, not used
#     here; add -md with it only if the target has no built-in nextn block.

BIN="${BIN:-/data/llama.cpp-b13104/llama-b13104/llama-server}"
DIR="${DIR:-/data/models/qwen4-35b-unsloth}"
MODEL="$DIR/UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf"
PLE="$DIR/engram/Qwen4-35B-A3B-engram-IQ4_NL.gguf_file"
MMPROJ="$DIR/mmproj-F16.gguf"

CTX="${CTX:-131072}"
NMAX="${NMAX:-2}"          # draft tokens (Unsloth recommends 2 or more; 3 is benchmarked)
MOE_CACHE="${MOE_CACHE:-5056}" # MiB of GPU expert cache; leaves a steady ~1.16 GiB free
NP="${NP:-1}"              # one slot gets the whole 128K
MTP="${MTP:-1}"            # 1 = draft-mtp, 0 = plain decode
VISION="${VISION:-0}"
PORT="${PORT:-8096}"
HOST="${HOST:-192.168.1.128}" # LAN interface only; 0.0.0.0 would also expose tailscale0
MODEL_ID="${MODEL_ID:-qwen4-35b-a3b}"

SPEC=()
if [ "$MTP" = "1" ]; then
    SPEC=( --spec-type draft-mtp --spec-draft-n-max "$NMAX" )
fi

ARGS=(
    -m "$MODEL" --ple "$PLE"
    -c "$CTX" -ctk q8_0 -ctv q8_0
    -ngl 99 -cmoe --moe-cache-mib "$MOE_CACHE"
    "${SPEC[@]}"
    -ub 512 -t 10 --parallel "$NP"
    --host "$HOST" --port "$PORT" --alias "$MODEL_ID"
    --jinja
)

if [ "$VISION" = "1" ]; then
    # keep the vision tower (F16 mmproj, ~0.9 GiB) on the CPU so it does not
    # take GPU memory from the expert cache; image encoding gets slower,
    # text decode is unaffected
    ARGS+=( -mm "$MMPROJ" --no-mmproj-offload )
fi

exec "$BIN" "${ARGS[@]}"
