#!/usr/bin/env bash
# Build SGLang at PR 55182 (Qwen4 day-zero) with the Rust frontend and
# Rust 1.100.1, into a dedicated venv.
set -euo pipefail

ROOT="${ROOT:-$HOME/sglang-qwen4}"
VENV="${VENV:-$HOME/venvs/sglang}"
RUST_VERSION="${RUST_VERSION:-1.100.1}"
JOBS="${JOBS:-$(nproc)}"
REF="${REF:-refs/pull/55182/head}"

if [ ! -d "$ROOT/.git" ]; then
    git clone --filter=blob:none https://github.com/sgl-project/sglang "$ROOT"
fi

git -C "$ROOT" fetch origin "$REF"
git -C "$ROOT" checkout --detach FETCH_HEAD

# The data-driven Rust MM allowlist omits qwen4_exp even though the Python
# Qwen VL processor handles it. Add the model type idempotently.
python3 - "$ROOT/python/sglang/srt/rust_server/multimodal.py" <<'PY'
import sys

path = sys.argv[1]
text = open(path).read()
if '"qwen4_exp"' not in text:
    text = text.replace(
        '"qwen3_5_moe",',
        '"qwen3_5_moe",\n                "qwen4_exp",\n                "qwen4",',
    )
    open(path, "w").write(text)
    print("patched qwen4_exp into", path)
else:
    print("qwen4_exp already present in", path)
PY

if ! command -v rustup >/dev/null 2>&1; then
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
        | sh -s -- -y --profile minimal
    # shellcheck disable=SC1091
    . "$HOME/.cargo/env"
fi

rustup toolchain install "$RUST_VERSION" --profile minimal \
    --component clippy --component rustfmt
export RUSTUP_TOOLCHAIN="$RUST_VERSION"
rustc --version
cargo --version

if [ ! -x "$VENV/bin/python" ]; then
    python3 -m venv "$VENV"
fi
"$VENV/bin/pip" install -U pip uv

cd "$ROOT"
"$VENV/bin/uv" pip install \
    --python "$VENV/bin/python" \
    --prerelease=allow \
    -e ./python

"$VENV/bin/python" - <<'PY'
import sglang
from sglang.srt.rust_extensions._server import Server
print("sglang", sglang.__version__)
print("rust extension ok")
PY

echo "Next: hf download RadixArk/Qwen4-35B-A3B-NVFP4 --local-dir \"\$HOME/models/qwen4-nvfp4\""
