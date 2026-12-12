#!/usr/bin/env bash
# Build llama.cpp at PR 33695 with the attn_mix tap, for sm_121 (DGX Spark).
set -euo pipefail

ROOT="${ROOT:-$HOME/llama.cpp-pr33695}"
JOBS="${JOBS:-$(nproc)}"
REF="${REF:-refs/pull/33695/head}"

if [ ! -d "$ROOT/.git" ]; then
    git clone --filter=blob:none https://github.com/ggml-org/llama.cpp "$ROOT"
fi

git -C "$ROOT" fetch origin "$REF"
git -C "$ROOT" checkout --detach FETCH_HEAD

export PATH="/usr/local/cuda/bin:${PATH}"

cmake -S "$ROOT" -B "$ROOT/build" \
    -DGGML_CUDA=ON \
    -DCMAKE_CUDA_ARCHITECTURES=121 \
    -DLLAMA_CURL=OFF \
    -DCMAKE_BUILD_TYPE=Release

cmake --build "$ROOT/build" -j "$JOBS" --target llama-server

"$ROOT/build/bin/llama-server" --version
