---
license: apache-2.0
base_model: ukisai/Swift-Qwen4-35B-A3B
tags:
  - gguf
  - llama.cpp
  - qwen4
  - dflash2
  - speculative-decoding
  - swift
pipeline_tag: text-generation
---

# Swift-Qwen4-35B-A3B GGUF with DFlash2

This repository carries the DFlash2 recipe and the measured benchmarks for the
official Swift Qwen4-35B-A3B Q8_0 GGUF. The weights themselves are the official
split files from ukisai/Swift-Qwen4-35B-A3B-GGUF; this repository adds the
DFlash2 Q8 drafter, the launcher and the evidence.

![Swift context sweep](https://huggingface.co/Jlfn/Swift-Qwen4-35B-A3B-GGUF/resolve/main/speed-bench/swift_ctx.png)

![Swift Promessi prose](https://huggingface.co/Jlfn/Swift-Qwen4-35B-A3B-GGUF/resolve/main/speed-bench/swift_promessi.png)

## Measured on the DGX Spark GB10

Target Q8_0, q8_0 K/V, 1M context, three unified slots, DFlash2 Q8 drafter with
n_max 7, p_min 0.5 and cumulative cutoff 0.30, on the PR #2 engine at commit
f3174e6b55d80c25d9b57c43ee4d082d56ad3b60. The fused K/V row-list path is
disabled with LLAMA_KV_ROWS_DISABLE=1; see the note below.

Short probe, 128 greedy tokens, temperature 0, thinking off:

| workload | decode | acceptance | accepted per step |
| --- | ---: | ---: | ---: |
| short code (merge_intervals) | 134.67 tok/s | 91.23% | 5.33 |
| short prose | 60.86 tok/s | 56.12% | 1.75 |
| Promessi 34.8K | 56.65 tok/s | 69.62% | 1.7 |
| 400-token code reference | 125.57 tok/s | 80.6% | 5.56 |
| 400-token prose reference | 57.72 tok/s | 61.7% | 1.77 |

The 34.8K prefill is 2060 tok/s. The short prompts prefill at 290 to 300 tok/s.

### Context sweep, code

The context is a real llama.cpp source file repeated to the target length, then
the merge_intervals task. Same 128 greedy tokens per point.

| ctx tokens | prefill | generation | acceptance |
| ---: | ---: | ---: | ---: |
| 1,875 | 1961.47 tok/s | 136.27 tok/s | 94.55% |
| 7,067 | 2065.23 tok/s | 107.17 tok/s | 79.69% |
| 27,781 | 1988.61 tok/s | 99.72 tok/s | 84.87% |
| 112,096 | 1794.15 tok/s | 118.69 tok/s | 89.83% |

### Context sweep, Promessi Sposi prose

The context is the Promessi Sposi prefix, and the model continues the book.

| ctx tokens | prefill | generation | acceptance |
| ---: | ---: | ---: | ---: |
| 2,073 | 2114.60 tok/s | 49.28 tok/s | 66.07% |
| 8,449 | 2233.64 tok/s | 44.30 tok/s | 47.22% |
| 34,831 | 2060.56 tok/s | 56.65 tok/s | 69.62% |

Prefill falls with context length, as attention cost grows. Generation is not
monotonic, because DFlash speed tracks draft acceptance, and acceptance depends
on the text at each prefix: the 8.4K Promessi prefix is a harder continuation
than the 34.8K one. The acceptance column is there so the shape is readable
rather than mysterious. The open diamond at 991K is not a book prefix: that
prompt repeats the book four times, and it is a prefill measurement first.

### One million tokens

A 991,329-token prompt, the book repeated four times, produced the first token
after 1,119 s at 886.1 tok/s prefill. The 16 generated tokens decoded at 19.5
tok/s with 25.0 percent acceptance. At this length the KV cache and the dense
attention path set the cost, and the measured draft acceptance on that short
decode is 25.0 percent, so the engine is prefill-bound; the prefill rate itself
falls from 2,115 tok/s at 2K to 886 tok/s at 991K.

## Accuracy and language

HumanEval is 87.80 percent (144 of 164) and HumanEval+ is 84.15 percent (138 of
164), measured on the same f3174e6b5 build with official evalplus, the OpenAI
chat backend, temperature 0.7, top_p 0.8, top_k 20, presence penalty 1.5, 512
tokens, one sample per problem, thinking off. The samples, the raw responses
and the result JSON are in codebench/.

The Swift model is multilingual-clean on its own. German and Japanese prompts
returned clean German and clean Japanese with no Chinese or English leakage.
The LPFchan multilingual head fix is not applied here, because the official
head already passes and replacing it has no measured benefit. The FP8 base
repository carries that fix.

## Engine

https://github.com/JLFN/llama.cpp/pull/2, branch qwen4-dflash2-upstream, commit
f3174e6b55d80c25d9b57c43ee4d082d56ad3b60, built from source for sm_121 on the
Spark.

LLAMA_KV_ROWS_DISABLE=1 keeps the dense QSA mask path. The fused row-list path
changes the draft probabilities: with it enabled the same binary accepts 80.31
percent on the short code probe instead of 91.23, and the greedy continuation
differs. The dense path is also faster on this model.

## Files

- DFLASH/qwen4-35b-a3b-dflash2-Q8_0.gguf: the 431 MB DFlash2 Q8 drafter.
- launch/start-swift-dflash.sh: stops an old server, then starts this model.
- speed-bench/: context and Promessi graphs, SVGs and CSVs.
- codebench/: the 164 HumanEval samples, the raw responses and the evalplus
  result JSON.
- Weights: ukisai/Swift-Qwen4-35B-A3B-GGUF, Q8_0 split 00001 and 00002, the
  standalone engram and mmproj-BF16.gguf.

## Quick start

Build llama.cpp from PR #2 at commit f3174e6b5 (branch
qwen4-dflash2-upstream): https://github.com/JLFN/llama.cpp/pull/2

Download the official Q8_0 split, mmproj-BF16.gguf and the drafter from this
repository. Then:

    Q4_DFLASH_P_CUM_MIN=0.30 LLAMA_KV_ROWS_DISABLE=1 llama-server \
      -m Q8_0/Swift-Qwen4-35B-A3B-Q8_0-00001-of-00002.gguf \
      --mmproj mmproj-BF16.gguf --no-mmproj-offload \
      --model-draft DFLASH/qwen4-35b-a3b-dflash2-Q8_0.gguf \
      --spec-type draft-dflash2 \
      --spec-draft-n-max 7 --spec-draft-p-min 0.5 \
      -c 1048576 -ctk q8_0 -ctv q8_0 \
      --parallel 3 --kv-unified \
      --batch-size 4096 --ubatch-size 2048 --cache-ram 8192 \
      --flash-attn on --lazy-mode on -ot per_layer_token_embd=CPU \
      --no-reasoning-preserve --jinja --metrics \
      -ngl 99 -t 20 --host 0.0.0.0 --port 8000 --alias Swift-Qwen4-35B-A3B

That is the exact command line of the benchmarked server. The split loader
picks up 00002 from the same directory automatically. The standalone engram
file is optional, because the bundled 00002 already contains the per-layer
table. `--no-mmproj-offload` keeps the projector on the CPU, and
`--cache-ram 8192` bounds the host prompt cache. LLAMA_KV_ROWS_DISABLE=1 keeps the dense QSA mask path;
the fused row-list path changes the draft probabilities and measured slower
on this model.

## Caveats

- HumanEval is 164 problems, one sample, official evalplus OpenAI chat backend
  at temperature 0.7, top_p 0.8, top_k 20, min_p 0, presence penalty 1.5, 512
  tokens, thinking off, measured on the f3174e6b5 build. The raw responses are
  kept alongside the samples.
- The 1M point is a prefill measurement: its prompt repeats the book four
  times, and its 16-token decode is not a throughput claim.
- The sweep points are deterministic but content-sensitive: a few tokens of
  difference in a prefix change the greedy continuation and therefore the
  acceptance. Each CSV records the exact ctx_tokens so a rerun can match it.
