---
project: Qwen4
plan_start_commit: ea536562c213d90cab4afd7c325e7fd21b224429
last_updated_commit: 04dfd0dbca345fc4f512aa659d3b084d463b8897
branch: recipe/qwen4-35b-a3b-spark
remote: https://github.com/JLFN/qwen4-35b-a3b-spark-recipes.git
handoff_written_at_context_usage: 65%
handoff_written_at: 2026-12-14T21:55:00+01:00
session_id: 01a275a5-36e1-7703-b6dd-d6dd757540fc
---

# HANDOFF Qwen4

Audience: the next agent. This file is executed, not read as prose.
Active unit: prepare a correct upstream llama.cpp PR following ggml-org/llama.cpp AGENTS.md, in phases; keep the 4070 and Spark servers working.

## 1. READ ORDER

1. Read /data/Qwen4/artifacts/upstream-pr-phases.md (full Phase 0-5 audit and duplicate matrix).
2. Read the upstream rules directly from the repo copy: /app/llama-pr2-master/AGENTS.md, CONTRIBUTING.md, skills/code-review/SKILL.md, .github/pull_request_template.md.
3. Read STATE (2), FACTS (4), then execute PLAN (3) from the first unfinished phase.
4. Re-run staleness checks (6) before trusting STATE.

## 2. STATE

- 4070 server: pid 712542 (restored after selector A/B), /app/llama-pr2-master/build-cuda89/bin/llama-server, 0.0.0.0:8096, cache 6000 MiB, ctx 131072, ub 1024, health ok, smoke chat ok.
- 4070 repos: /app/llama-pr2-push clean on qwen4-dflash2-upstream at 487d8e5fb, pushed to JLFN PR #2.
- /app/llama-pr2-master: qwen4-rebased at 1b68152f5 (upstream master f5b4584c7 + 15 rebased commits + scratch fix), behind latest upstream master 1c67757a4 (checked 2026-12-14; selector patch base 2d35c7a3e, dflash2.cpp unchanged since, patch applies cleanly to 1c67757a4). It includes a5707e616 which reverses merged PR 33778 (MTP hnorm global norm); do not submit and plan to drop it from fork branch.
- /app/llama-pr2-master: qwen4-remote at 9006ad733 (qwen4-rebased + graph + workflow files restored to fork main) pushed to origin/qwen4-rebased. It is NOT upstream-PR-ready. Fork master remains e3473aa5c.
- gh token scopes: gist, read:org, repo, workflow; workflow scope added 2026-12-14 via browser device auth with gh auth refresh -h github.com -s workflow and verified with gh auth status.
- Spark server: pid 720406 on 0.0.0.0:8000, clean tip 487d8e5fb, shortlist branch deleted and commit 07b894492 pruned, graph reuse enabled.
- Fresh 4070 rebased probe: code 202.44 decode / 220.15 prefill / 82.93 pct; prose 104.17 / 228.82 / 62.35; 32K promessi 85.02 / 2158.57 / 63.64.
- Old 487 4070 probe: code 199.10 / 223.14 / 82.93; prose 105.01 / 228.58 / 62.35; promessi 84.86 / 2140.76 / 63.64. Warm merge_intervals: old 194.13, rebased 195.09.
- Phase 0 and Phase 1 complete. Phase 2/3/4 complete for DFlash2 selector anchor skip; branch upstream-dflash2-selector in /app/llama-pr2-selector is rebased onto upstream master 1c67757a4 with commit 25eedddfb (src/models/dflash2.cpp only, 76 insertions, 34 deletions, Assisted-by: Grok), pushed to origin/upstream-dflash2-selector. CUDA sm_89 build ok on 1c67757a4. GPU A/B evidence /data/Qwen4/artifacts/upstream-dflash2-selector-bench.md (outputs byte-identical, acceptance identical, deltas within noise). PR opened 2026-12-14: https://github.com/ggml-org/llama.cpp/pull/34734 (one open PR for JLFN); CI checks were not yet reported at creation.

## 3. PLAN (phases)

- Phase 0 DONE: AGENTS.local.md absent; AGENTS.md, CONTRIBUTING.md, PR template, code-review skill read; JLFN has no upstream PRs, new-contributor limit is one open PR; latest upstream master e80a04cbb.
- Phase 1 DONE: duplicate audit in /data/Qwen4/artifacts/upstream-pr-phases.md. Aggregate branch is blocked by duplicate-work fail-closed. First 9 commits match open PR 33695 (head 048e09ffd); feature source overlaps 33879; PLE host gather/cache overlaps 33976 and 34015; per-width CUDA graph cache overlaps 31004; sparse q8_0 attention overlaps merged 33682 and open 34075/34607; scheduler plan reuse overlaps open 31156/16548; prefetch overlaps 32515.
- Phase 2 SELECTED and prepared: DFlash2 selector anchor skip (2cef dflash2 part, src/models/dflash2.cpp) on clean branch upstream-dflash2-selector at 2d35c7a3e in /app/llama-pr2-selector. Patch applies cleanly to latest master 1c67757a4; dflash2.cpp unchanged between the two commits. MTP hnorm (a5707e616) is REJECTED: upstream master already applies global hc*n_embd RMSNorm from merged PR 33778 (fixes issue 33723), and a5707 reverses it. Converter class swap overlaps open issue 33728 claimed by open PR 33695. Never submit aggregate branch upstream. Local commit awaits contributor commit message.
- Phase 2 also: run code-review self-review per skill (Prior review context, Scope/quick-reject, Security, General, ggml/backend/cuda/public API/model checklists); fix blocking findings; remove stray files from branch.
- Phase 3 DONE for selector slice: sm_89 build ok; model-naming script OK 186; git diff --check and manual .editorconfig checks pass; test-backend-ops N/A (no ggml/CUDA change); real-weight model test and equivalent probe on RTX 4070 SUPER CUDA sm_89 in /data/Qwen4/artifacts/upstream-dflash2-selector-bench.md (outputs byte-identical, acceptance identical, decode within noise); 4070 server restored pid 712542.
- Phase 4: upstream commit trailers use Assisted-by, never Co-authored-by; PR template sections filled; AI usage disclosure YES truthfully; PR text follows AGENTS writing rules (no headings/bold/emoji/long bullets, long data in details block, footer _Written with <assistant>_). Code-review skill says agent must never write PR comments/reviews and should not draft PR text/commit message/reviewer replies for the contributor.
- Phase 5: explicit user confirmation required before git commit, git push, gh issue create, gh pr create; workflow scope verified 2026-12-14; push one PR and verify CI; do not open multiple PRs at once.
- Fork option: upstream AGENTS exempts forks. If user wants all rebased work in one PR, use JLFN fork, not upstream.

## 4. FACTS

- 4070 config: /app/models/swift-gsq-rco/start-gsq-pr2.sh (BIN, HOST 0.0.0.0, PORT 8096, MOE_CACHE 6000, CTX 131072, UB 1024) calling start-gsq-dflash.sh; probe.py; env Q4_DFLASH_P_CUM_MIN=0.30, LLAMA_KV_ROWS_DISABLE=1; DFlash2 n_max 7, p_min 0.5; reasoning effort xhigh (model card).
- 4070 target HF: ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF, Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_S-00001-of-00002.gguf sha b1e11fac9c155611f1815ef5e7c1e5fc375a7864184326e544e711fa6b310de3; ngram/Qwen4-35B-A3B-ngram-Q8_0.gguf_file sha 537fac733dd303202d4d13e517fd27eb0726b4e6452a45ae6540fa5db067ba0e; mmproj-Qwen4-35B-A3B-BF16.gguf sha 93d26db1c905ea7fe0635cd85ff7622c477b94dc5d6fbe3f9926a14ad123d69a.
- Draft HF: huggingface.co/Jlfn/Qwen4-35B-A3B-FP8-GGUF DFLASH/qwen4-35b-a3b-dflash2-q8.gguf 431 MB sha 09b547f97a4f11c80c168fff22661a1ae2f72b0b3d5e51786723bf8c3a47d69a; source RadixArk/Qwen4-35B-A3B-Dflash2.
- Spark Swift Q8 sources: ukisai/Swift-Qwen4-35B-A3B-GGUF weights; Jlfn/Swift-Qwen4-35B-A3B-GGUF drafter/launcher/recipe.
- Build flags 4070: cmake Release, CUDA 13 sm_89, GGML_CUDA=ON, GGML_NATIVE=ON (-march=native uses AVX2), GGML_AVX=OFF, GGML_BACKEND_DL=OFF, LLAMA_CURL=OFF, GGML_CCACHE=ON; target llama-server.
- PLE Q8_0 host gather code: src/models/qwen4exp.cpp:19 row dequant, 1709-1727 row cache, 1814-1819 host_gather; commit 6798b0bc0.
- Plan capture/scratch clone code: ggml/src/ggml-backend.cpp:2863 plan_capture, 2890-2915 scratch count/alloc, 3049 scratch remap; src/llama-context.cpp:1992 capture, 2002-2004 use_plan, 3319 graph_compute_plan; commit 6668138ee, 99e74b2ba, 1b68152f5.
- CUDA graph cache code: ggml/src/ggml-cuda/ggml-cuda.cu:580,890-924; sparse q8_0 vec FA: ggml/src/ggml-cuda/fattn-vec.cuh:20,276-291.
- kpool scratch: src/llama-memory-hybrid-idx.cpp:641,764, src/llama-memory-hybrid-idx.h:114-148.
- DFlash2 selector/cutoff: src/models/dflash2.cpp:120,143-158; common/speculative.cpp:1710,1781-1803.
- MTP hnorm: src/models/qwen4exp.cpp:351,674; converter selector BF16/ty: conversion/qwen.py:898-901,941.
- Artifacts: /data/Qwen4/artifacts/upstream-pr-phases.md; upstream-dflash2-selector.patch; upstream-dflash2-selector-bench.md; run-selector-ab.sh; selector-base.json; selector-patched.json; selector-ab-run.log; 4070-old-vs-rebased.png; 4070-rebased-probe-final.json. Backup: /app/backups/llama-4070-backup-20261214.
- Constraints: MOE cache 8000 OOM at ctx 131072; ubatch 2048 OOM at cache 6000; ubatch 1024 fits. Pure upstream master OOMed at 6000; rebased with our memory fixes fits.

## 5. OPEN

- OPEN-1: local commit 25eedddfb created and pushed; PR 34734 open | status: closed | blocked_by: none.
- OPEN-2: workflow scope added and verified 2026-12-14 via browser device auth | status: closed | blocked_by: none.
- OPEN-3: confirmation given 2026-12-14 ("yes its ok we have ai usaged disacloure lets continue") for commit, push, PR | status: closed | blocked_by: none.
- OPEN-4: PR body with AI usage disclosure, model/HF details and full benchmark output posted in PR 34734 | status: closed | blocked_by: none.
- OPEN-5: decide whether to drop reversing hnorm commit a5707e616 from fork branches | owner: user | blocked_by: none.
- OPEN-6: monitor CI checks and review feedback on PR 34734 | owner: agent | status: open | checkpoint 2026-12-14 22:40: labeler and video-demo-label queued, 0 reviews/comments, mergeable_state blocked. Next: gh pr checks 34734 --repo ggml-org/llama.cpp.
- OPEN-7: next upstream PR is blocked by ggml-org/llama.cpp AGENTS.md new-contributor rule (no merged PR and PR 34734 open; only one open PR allowed). Do not prepare/open a second upstream PR until 34734 is merged or closed. If the user meant the scratch plan fix 1b68152f5, it builds on local commit 99e74b2ba (plan capture not in upstream) and overlaps open PR 31156, so requires issue/discussion first. Fork PRs are exempt.

## 6. STALENESS AND PROGRESS

Run first:

    cd /app/llama-pr2-master && git log --oneline -5 && git status --short && git branch -vv
    git ls-remote origin refs/heads/qwen4-rebased refs/heads/master
    pgrep -a -x llama-server | cut -c1-160
    curl -s -m 3 http://127.0.0.1:8096/health
    git -C /data/Qwen4 status --short

- Trust git refs, probe JSONs and server binary path over prose.
- Latest upstream master checked after selector prep: 1c67757a4 (re-check before push).

## 7. WRITER CONTRACT

- Keep STATE <= 15 lines; keep OPEN <= 15 lines; facts as key: value.
- Record file:line references for every claim.
- Re-verify STATE lines before trusting them; mark unverified otherwise.
- Replace this handoff on rewrite; do not keep stale duplicate handoff files.
