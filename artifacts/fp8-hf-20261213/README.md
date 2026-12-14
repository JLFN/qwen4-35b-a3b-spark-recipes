---
license: apache-2.0
base_model: Qwen/Qwen4-35B-A3B-FP8
tags:
  - gguf
  - llama.cpp
  - qwen4
  - qwen4_moe
  - moe
  - dflash2
  - speculative-decoding
language:
  - en
  - zh
pipeline_tag: text-generation
---

# Qwen4-35B-A3B FP8 GGUF for llama.cpp: DFlash2

Qwen/Qwen4-35B-A3B-FP8 converted to Q8_0 for llama.cpp, with the native
1,048,576-token context and the RadixArk DFlash2 drafter, measured on the DGX
Spark GB10 with the PR #2 engine at commit f3174e6b5. Short code decodes at
95.8 tok/s with 83.1 percent draft acceptance, the 400-token code reference at
98.5, the 112K code context at 83.4, and a 991K prefill runs at 809.7 tok/s
with a 1,225 s time to first token. HumanEval is 89.63 percent and HumanEval+
is 84.76 percent.

![Context sweep](https://huggingface.co/Jlfn/Qwen4-35B-A3B-FP8-GGUF/resolve/main/speed-bench/fp8_ctx.png)

![Promessi prose](https://huggingface.co/Jlfn/Qwen4-35B-A3B-FP8-GGUF/resolve/main/speed-bench/fp8_promessi.png)

## Weights and the output head

The published file is 81,857,033,088 bytes, 1,054 tensors, sha256
7785387c60636a285283e504b9c77b34326295e4b3f1401130dc48d31fea5c06. Its
output.weight is the original Qwen4 head, sha256
a29b3d574cd7253a4c0dee370b69f27ce6cfbed69bc537c6680423ed0e4d54e3.

The December 13 multilingual-fix head (sha256
7108ad87231d0466abf4a76bdd813b9dcc21df451d74a755ca8a88dc51122a50) was spliced
locally and measured; it is not in this file. Restoring the original head into
a copy of the local build reproduced the published sha256 exactly, so every
number below describes this download.

## Measured on the DGX Spark GB10

Target Q8_0, q8_0 K/V, 1M context, three unified slots, DFlash2 Q8 drafter with
n_max 7, p_min 0.5 and cumulative cutoff 0.30, on the PR #2 engine at commit
f3174e6b55d80c25d9b57c43ee4d082d56ad3b60, built for sm_121. The fused K/V
row-list path is disabled with LLAMA_KV_ROWS_DISABLE=1.

Short probe, 128 greedy tokens, temperature 0, thinking off:

| workload | decode | acceptance | accepted per step |
| --- | ---: | ---: | ---: |
| short code (merge_intervals) | 95.81 tok/s | 83.06% | 5.12 |
| short prose | 40.71 tok/s | 56.12% | 1.75 |
| Promessi 34.8K | 27.59 tok/s | 37.74% | 1.19 |
| 400-token code reference | 98.45 tok/s | 82.6% | 5.48 |
| 400-token prose reference | 41.65 tok/s | 61.1% | 1.76 |

The short prompts prefill at 254 to 258 tok/s; the 34.8K Promessi prefix
prefills at 1,857 tok/s. The 400-token references are a separate harness with
a 400-token limit; they are not comparable to the 128-token probe point by
point.

### Context sweep, code

The context is a real llama.cpp source file repeated to the target length, then
the merge_intervals task. Three runs per point, the first discarded as warmup,
128 greedy tokens.

| ctx tokens | prefill | generation | acceptance |
| ---: | ---: | ---: | ---: |
| 1,875 | 1887.16 tok/s | 102.40 tok/s | 90.52% |
| 7,067 | 1853.44 tok/s | 84.39 tok/s | 86.55% |
| 27,781 | 1877.20 tok/s | 71.47 tok/s | 80.17% |
| 112,096 | 1757.55 tok/s | 83.43 tok/s | 85.71% |

### Context sweep, Promessi Sposi prose

The context is the Promessi Sposi prefix, and the model continues the book.
Two measured runs per point after one discarded warmup, 128 greedy tokens.

| ctx tokens | prefill | generation | acceptance |
| ---: | ---: | ---: | ---: |
| 2,073 | 2016.35 tok/s | 32.64 tok/s | 54.17% |
| 8,449 | 2181.00 tok/s | 35.42 tok/s | 54.67% |
| 34,834 | 2046.33 tok/s | 30.98 tok/s | 52.54% |

Generation follows acceptance, and acceptance depends on the text at each
prefix, which is why the curve is not monotonic. Every CSV records the exact
ctx_tokens so a rerun can match it.

### One million tokens

A 991,329-token prompt, the book repeated four times, produced the first token
after 1,224.7 s at 809.7 tok/s prefill. The 16 generated tokens decoded at
15.78 tok/s with 25.0 percent acceptance. At this length the KV cache and the
attention path set the cost, so the engine is prefill-bound. The open diamond
in the Promessi chart is this point.

## Accuracy

HumanEval is 89.63 percent (147 of 164) and HumanEval+ is 84.76 percent (139 of
164), measured on f3174e6b5 with official evalplus, the OpenAI chat backend,
temperature 0.7, top_p 0.8, top_k 20, min_p 0, presence penalty 1.5, 512
tokens, one sample per problem, thinking off. The samples, raw responses and
result JSON are in codebench/published_original_head/.

## The December 13 head fix

The fixed head was spliced from the LPFchan multilingual fix and measured on
the same engine. It changes the output distribution, and on this engine it did
not improve accuracy or language behavior:

| measurement | published head | fixed head |
| --- | ---: | ---: |
| short code decode / acceptance | 95.81 tok/s / 83.06% | 100.25 tok/s / 85.12% |
| short prose decode / acceptance | 40.71 tok/s / 56.12% | 44.94 tok/s / 57.43% |
| 400-token code decode / acceptance | 98.45 tok/s / 82.6% | 81.26 tok/s / 81.5% |
| 400-token prose decode / acceptance | 41.65 tok/s / 61.1% | 43.49 tok/s / 64.8% |
| code 1.9K / 7.1K / 28K / 113K decode | 102.4 / 84.4 / 71.5 / 83.4 | 104.1 / 69.0 / 68.4 / 79.4 |
| HumanEval | 89.63% (147/164) | 87.20% (143/164) |
| HumanEval+ | 84.76% (139/164) | 82.93% (136/164) |
| 1M prefill / TTFT | 809.7 tok/s / 1,224.7 s | 751.4 tok/s / 1,319.8 s |

German and Japanese prompts return clean German and clean Japanese with both
heads: zero CJK ideographs in the German reply, zero Latin letters in the
Japanese reply, checked at temperature 0. On this engine the published
original head is the better measured configuration, and it is what this
repository ships. The fixed head is documented for the record, not published.

## Engine

https://github.com/JLFN/llama.cpp/pull/2, branch qwen4-dflash2-upstream, commit
f3174e6b55d80c25d9b57c43ee4d082d56ad3b60.

DFlash2 feeds the drafter the attn_mix stream captured at five target layers
rather than the mean of the hyper-connection streams, and stops a draft block
when its cumulative probability falls below 0.30. Both are required for the
acceptance above; without the tap the drafter sees the wrong stream and
acceptance falls sharply.

## Files

- Qwen4-35B-A3B-FP8-Q8_0.gguf: the target, 76.24 GiB, 1,054 tensors.
- mmproj-F16.gguf: the vision projector.
- DFLASH/qwen4-35b-a3b-dflash2-q8.gguf: the Q8 DFlash2 drafter, 431 MB,
  sha256 09b547f97a4f11c80c168fff22661a1ae2f72b0b3d5e51786723bf8c3a47d69a.
- speed-bench/fp8_ctx.csv, fp8_promessi.csv and their png/svg: the two sweeps.
- codebench/published_original_head/ and codebench/fixed_head/: the HumanEval
  samples, raw responses and eval results for both heads.
- MTP/ and tools/: earlier MTP heads and conversion tools, kept for reference.
  MTP is retired; DFlash2 is faster where it matters.

## Quick start

Build llama.cpp from PR #2 at commit f3174e6b5, then:

    Q4_DFLASH_P_CUM_MIN=0.30 LLAMA_KV_ROWS_DISABLE=1 llama-server \
      -m Qwen4-35B-A3B-FP8-Q8_0.gguf \
      --mmproj mmproj-F16.gguf --no-mmproj-offload \
      --model-draft DFLASH/qwen4-35b-a3b-dflash2-q8.gguf \
      --spec-type draft-dflash2 \
      --spec-draft-n-max 7 --spec-draft-p-min 0.5 \
      -c 1048576 -ctk q8_0 -ctv q8_0 \
      --parallel 3 --kv-unified \
      --batch-size 4096 --ubatch-size 2048 --cache-ram 8192 \
      --flash-attn on --lazy-mode on -ot per_layer_token_embd=CPU \
      --no-reasoning-preserve --jinja --metrics \
      -ngl 99 -t 20 --host 0.0.0.0 --port 8000 --alias Qwen4-35B-A3B

That is the exact command line of the benchmarked server.

## Caveats

- HumanEval is 164 problems, one sample, official evalplus OpenAI chat backend
  at temperature 0.7, top_p 0.8, top_k 20, min_p 0, presence penalty 1.5, 512
  tokens, thinking off. One sample puts the standard error near 2.3 points, so
  the 4-problem gap between the two heads is not a large effect on its own; it
  is reported with the raw samples so it can be checked.
- The 1M point is a prefill measurement: its prompt repeats the book four
  times, and its 16-token decode is not a throughput claim.
- The sweep points are deterministic but content-sensitive: a few tokens of
  difference in a prefix change the greedy continuation and therefore the
  acceptance.
- q8_0 K/V is an 8-bit context cache, chosen to fit 1M tokens on this machine.
- The head comparison used one HumanEval run per head and one speed suite per
  head; the per-point spread is in the raw JSON.
