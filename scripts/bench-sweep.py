#!/usr/bin/env python3
"""Context and Promessi sweeps for the Swift Q8_0 DFlash2 recipe on the Spark.

Regenerates the two CSVs behind the HF card:

    speed-bench/swift_ctx.csv       code task at ~1.8K, 7.1K, 28K, 113K
    speed-bench/swift_promessi.csv  Promessi prose at ~2.1K, 8.6K, 34.8K

Protocol, identical for both sweeps: 128 greedy generated tokens, temperature
0, thinking off, cache_prompt false so every run does a full prefill. The code
context is a real source file repeated to the target length and then the
merge_intervals task; the prose context is the Promessi Sposi prefix.

Usage: bench-sweep.py <port> <out-prefix>
"""
import json
import os
import statistics
import sys
import time
import urllib.request

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8000
PREFIX = sys.argv[2] if len(sys.argv) > 2 else "swift"
BASE = f"http://127.0.0.1:{PORT}"

PROMESSI = os.environ.get(
    "PROMESSI", "/home/leandro/qwen4-fp8-llamacpp/speed-bench/promessi_sposi.txt"
)
CODE_FILLER = os.environ.get(
    "CODE_FILLER", "/home/leandro/llama-pr2-clean/src/llama-context.cpp"
)

CODE_TASK = (
    "Write a Python function merge_intervals(intervals) that merges all "
    "overlapping intervals. Include a docstring, type hints and three unit "
    "tests. Output only the code, no explanation."
)

CTX_TARGETS = [1823, 7143, 28312, 112985]
PROSE_TARGETS = [2122, 8576, 34831]
CHARS_PER_TOKEN = 3.6
# Prose is denser: 117964 chars of Promessi is 34831 tokens (3.387 chars/token).
PROSE_CHARS_PER_TOKEN = 3.387


def post(path, body, timeout=3600):
    req = urllib.request.Request(
        BASE + path,
        data=json.dumps(body).encode(),
        headers={"Content-Type": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.load(resp)


def row_from(timings):
    draft_n = float(timings.get("draft_n") or 0)
    draft_acc = float(timings.get("draft_n_accepted") or 0)
    pred_n = int(timings.get("predicted_n") or 0)
    return {
        "ctx_tokens": int(timings.get("prompt_n") or 0),
        "predicted_n": pred_n,
        "prefill_tps": round(float(timings.get("prompt_per_second") or 0), 2),
        "decode_tps": round(float(timings.get("predicted_per_second") or 0), 2),
        "draft_n": int(draft_n),
        "draft_accepted": int(draft_acc),
        "accept_pct": round(100.0 * draft_acc / draft_n, 2) if draft_n else 0.0,
    }


def chat(prompt, label):
    body = {
        "model": "Qwen4-35B-A3B",
        "messages": [{"role": "user", "content": prompt}],
        "max_tokens": 128,
        "temperature": 0.0,
        "cache_prompt": False,
        "reasoning_effort": "off",
        "chat_template_kwargs": {"enable_thinking": False},
    }
    t0 = time.time()
    d = post("/v1/chat/completions", body)
    r = row_from(d.get("timings") or {})
    r["wall_s"] = round(time.time() - t0, 2)
    print(f"[{label}] {json.dumps(r)}", flush=True)
    return r


def completion(prompt, label):
    body = {
        "prompt": prompt,
        "n_predict": 128,
        "temperature": 0.0,
        "cache_prompt": False,
        "stream": False,
    }
    t0 = time.time()
    d = post("/completion", body)
    r = row_from(d.get("timings") or {})
    r["wall_s"] = round(time.time() - t0, 2)
    print(f"[{label}] {json.dumps(r)}", flush=True)
    return r


def repeat_to(src, target_tokens):
    need = max(0, int(target_tokens * CHARS_PER_TOKEN) - 400)
    if not src:
        return ""
    return (src * (need // len(src) + 1))[:need]


def summarize(rows):
    return {
        "ctx_tokens": int(statistics.median(r["ctx_tokens"] for r in rows)),
        "prefill_tps": round(statistics.median(r["prefill_tps"] for r in rows), 2),
        "gen_tps": round(statistics.median(r["decode_tps"] for r in rows), 2),
        "accept_pct": round(statistics.median(r["accept_pct"] for r in rows), 2),
    }


def main():
    code_src = open(CODE_FILLER, encoding="utf-8", errors="replace").read()
    book = open(PROMESSI, encoding="utf-8").read()

    ctx_rows, pro_rows, detail = [], [], {"ctx": [], "promessi": []}

    for target in CTX_TARGETS:
        prompt = repeat_to(code_src, target) + "\n\n" + CODE_TASK
        rows = [chat(prompt, f"ctx_{target}") for _ in range(3)]  # 1 warmup + 2
        ctx_rows.append(summarize(rows[1:]))
        detail["ctx"].append(rows)

    for target in PROSE_TARGETS:
        prompt = book[: int(target * PROSE_CHARS_PER_TOKEN)]
        rows = [completion(prompt, f"promessi_{target}") for _ in range(2)]
        pro_rows.append(summarize(rows))
        detail["promessi"].append(rows)

    with open(f"{PREFIX}_ctx.csv", "w", encoding="utf-8") as f:
        f.write("ctx_tokens,prefill_tps,gen_tps\n")
        for r in ctx_rows:
            f.write(f'{r["ctx_tokens"]},{r["prefill_tps"]:.2f},{r["gen_tps"]:.2f}\n')

    with open(f"{PREFIX}_promessi.csv", "w", encoding="utf-8") as f:
        f.write("ctx_tokens,prefill_tps,gen_tps\n")
        for r in pro_rows:
            f.write(f'{r["ctx_tokens"]},{r["prefill_tps"]:.2f},{r["gen_tps"]:.2f}\n')

    with open(f"{PREFIX}_sweep.json", "w", encoding="utf-8") as f:
        json.dump({"summary": {"ctx": ctx_rows, "promessi": pro_rows}, "raw": detail}, f, indent=2)

    print("CTX:", json.dumps(ctx_rows, indent=2), flush=True)
    print("PROMESSI:", json.dumps(pro_rows, indent=2), flush=True)


if __name__ == "__main__":
    main()
