#!/usr/bin/env bash
# Swift-Qwen4-35B-A3B Q8_0 split + DFlash2 on the best measured engine.
# Measured: 130.97 code, 54.41 prose, 44.81 at 34.8K; acceptance 88.03 / 56.82 / 54.41.
set -Eeuo pipefail
export MODEL="${MODEL:-$HOME/models/swift-official/Q8_0/Swift-Qwen4-35B-A3B-Q8_0-00001-of-00002.gguf}"
export MMPROJ="${MMPROJ:-$HOME/models/swift-official/mmproj-BF16.gguf}"
export MODEL_ID="${MODEL_ID:-Swift-Qwen4-35B-A3B}"
export LOG="${LOG:-$HOME/qwen4-opt-20261213/best/swift-server.log}"
exec "$HOME/qwen4-fp8-llamacpp/start-best.sh"
