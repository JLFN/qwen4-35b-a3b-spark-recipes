#!/usr/bin/env bash
# Speed test for the best measured Qwen4 DFlash2 setup.
# Runs probe.py (short code/prose + 34.8K) and bench_ref.py (400 tok).
set -Eeuo pipefail

PORT="${PORT:-8000}"
OUT_ROOT="${OUT_ROOT:-$HOME/qwen4-opt-20261213/best}"
RUN="${RUN:-$(date +%Y%m%d-%H%M%S)}"
DIR="$OUT_ROOT/$RUN"
mkdir -p "$DIR"

if ! curl -sf -m 3 "http://127.0.0.1:$PORT/health" >/dev/null; then
    echo "server not healthy on port $PORT; starting best setup" >&2
    PORT="$PORT" LOG="$DIR/server.log" "$HOME/qwen4-fp8-llamacpp/start-best.sh"
fi

echo "=== artifact dir: $DIR"
python3 "$HOME/qwen4-bench-20261212/probe.py" "$PORT" "$DIR/probe.json" | tee "$DIR/probe.log"
python3 "$HOME/qwen4-tools/bench/bench_ref.py" "$PORT" code 3 | tee "$DIR/ref_code.txt"
python3 "$HOME/qwen4-tools/bench/bench_ref.py" "$PORT" prose 3 | tee "$DIR/ref_prose.txt"

python3 - "$DIR" <<'PY'
import json, os, sys
d = json.load(open(os.path.join(sys.argv[1], "probe.json")))
print("=== summary")
for k, v in d.items():
    print("%-14s decode %s tok/s  accept %s%%  mean %s  prefill %s tok/s" % (
        k, v.get("median_decode_tps"), v.get("median_accept_pct"),
        v.get("median_mean_accepted"), v.get("median_prefill_tps")))
PY
echo "=== done: $DIR"
