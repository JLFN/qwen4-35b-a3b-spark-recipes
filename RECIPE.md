# Qwen4-35B-A3B on a DGX Spark: DFlash2 and NVFP4 recipes

Status as of 2026-12-12. Two serving paths are recorded here. Path A is
measured on the Spark. Path B is verified against upstream sources but has
not been run on this machine yet.

Hardware: NVIDIA DGX Spark, GB10, 121 GB unified memory, sm_121,
Ubuntu 24.04.5 LTS on aarch64, driver 580.196.07, CUDA 13.0.88.
Host name the Spark, LAN address <spark-lan-ip>.

## Path A: llama.cpp with the Q8 DFlash2 drafter (measured)

### Result

Harness: bench_ref.py, code prompt, 400 generated tokens, temperature 0,
median of three, one stream. Target Qwen4-35B-A3B FP8 converted to Q8_0.
Drafter: RadixArk DFlash2, Q8_0 matrices with Q8_0 selector codebooks,
431 MB.

| Build | Drafts | p_min | Decode tok/s | Acceptance | Tok/step |
| --- | ---: | ---: | ---: | ---: | ---: |
| upstream master 2ce91a9 | 5 | 0.30 | 68.2 | 59.3% | 3.97 |
| PR 33695 a659fb2 | 5 | 0.30 | 84.10 | 75.8% | 4.65 |
| PR 33695 a659fb2 | 7 | 0.30 | 93.73 | 70.2% | 5.71 |
| PR 33695 a659fb2 | 7 | 0.50 | 95.23 | 81.2% | 5.63 |
| PR 33695 a659fb2 | 7 | 0.70 | 88.22 | 89.4% | 4.94 |

Prose at n_max 7: 36.98 tok/s at p_min 0.5 and 34.90 at 0.7, so DFlash2 does
not improve prose. Reference MTP numbers from earlier work: 69.2 tok/s with
the Q8_0 head and 78.5 with only output.weight at Q2_K; those were not
re-measured in the same session.

The gain comes from PR 33695. Upstream llama.cpp fed the drafter the mean of
the Qwen4 hyper-connection streams. The RadixArk checkpoint was trained on
attn_mix.cur, the input to attention. The PR captures attn_mix at each target
tap. The server log then prints:

    DFlash target layer input = attn_mix (checkpoint fallback)
    block_size=8, mask_token_id=248077, n_extract=5

### Artifacts on the Spark

- $HOME/models/Qwen4-35B-A3B-FP8-Q8_0.gguf, the target.
- $HOME/models/qwen4-dflash2/qwen4-35b-a3b-dflash2-llamacpp.gguf,
  431 MB, sha256 09b547f97a4f11c80c168fff22661a1ae2f72b0b3d5e51786723bf8c3a47d69a.
- $HOME/models/qwen4-dflash2/qwen4-35b-a3b-dflash2-q8-bf16sel.gguf,
  550 MB, sha256 9a8310a90dd4f7456fcf646fba21c506b34ec3df7b7dd770cb39056f1a949a5b.

Both drafters are architecture dflash with 81 tensors, target_layers
20/24/28/32/36, tokenizer.ggml.pre=qwen4, and no output.weight; the drafter
borrows the target's output projection. A 539 MB file with architecture
qwen4_dflash2 and 85 tensors exists under /data/dflash2-qwen4-art and is not
loadable by this loader.

### Build the PR binary

    cd ~
    git -C ~/llama.cpp-master fetch -q origin pull/33695/head:pr33695
    git -C ~/llama.cpp-master worktree add -f ~/llama.cpp-pr33695 pr33695

    cd ~/llama.cpp-pr33695
    export PATH=/usr/local/cuda/bin:$PATH
    cmake -S . -B build \
      -DGGML_CUDA=ON \
      -DCMAKE_CUDA_ARCHITECTURES=121 \
      -DLLAMA_CURL=OFF \
      -DCMAKE_BUILD_TYPE=Release
    cmake --build build -j20 --target llama-server

This produced build 12995 at commit a659fb2. The PR is open, not merged. Its
base is the 8 December master, so a production build should rebase the capture
change onto current master.

### Run

    BIN=$HOME/llama.cpp-pr33695/build/bin/llama-server \
    SPEC=draft-dflash2 \
    DRAFT=$HOME/models/qwen4-dflash2/qwen4-35b-a3b-dflash2-llamacpp.gguf \
    NMAX=7 PMIN=0.5 PARALLEL=3 \
    $HOME/qwen4-fp8-llamacpp/start-qwen4-fp8-mtp5.sh

The launcher adds the target, 1,048,576 context, q8_0 K/V, three unified
slots, batch 4096, ubatch 2048, the PLE table on the CPU, the vision tower on
the CPU, and the multimodal projector.

### Tuning notes

- n_max 7 is the trained block minus one after clamping; asking for 8 clamps
  to 7.
- p_min 0.5 is the best measured point for code. 0.7 raises acceptance but
  loses throughput because the verify batch shrinks.
- The draft KV cache defaults to F16; q8_0 draft KV buys nothing at this size.
- Do not mix the draft's selector with the target's FP4 KV cache; the card's
  warning applies to SGLang, and llama.cpp already uses F16 draft KV.

## Path B: SGLang 1.0 with the NVFP4 target and MTP-2 (planned)

### Why this path

The RadixArk NVFP4 target stores MoE experts at about 0.5 bytes per weight
instead of about 1.06 for Q8_0. On a bandwidth-bound GB10 that halves the
dominant verify traffic, and SGLang has native NVFP4 and fused DFlash/MTP
kernels plus whole-step CUDA graphs that llama.cpp lacks. This is the
structural advantage described in agy's advice. The trade is that the target
must be in HF format and SGLang must be installed.

### Verified support in upstream SGLang

- PyPI 1.0.0, requires Python 3.11 or newer, torch 2.14.1, flashinfer
  cu13 0.7.4, transformers 5.19.0.
- Qwen4MoeForConditionalGeneration maps to Qwen4ExpForConditionalGeneration
  (python/sglang/srt/configs/qwen4_exp.py:199).
- Qwen4 MTP is implemented in python/sglang/srt/models/qwen4_exp_mtp.py
  (Qwen4ExpForCausalLMMTP).
- MTP runs through the EAGLE path; NEXTN is an alias. The documented MTP-2
  example is num_steps 1, eagle_topk 1, num_draft_tokens 2.
- DFLASH and DFlash2 are implemented, including selector handling and fused
  selection, if the drafter is wanted later.
- ModelOpt W4A16_NVFP4 is implemented in the quantization layer.
- DGX Spark is listed in the supported hardware table, and the tree has an
  is_sm121() device check.

The model card's pinned fork, radixark/sglang-day0-qwen4, no longer exists
publicly. Upstream now carries the Qwen4 target and DFLASH2 code, so the fork
is not needed for a first attempt.

### Rust scope

SGLang 1.0 ships Rust crates under rust/ and a separate sgl-router. The
sglang-server crate is a Rust HTTP frontend and request-processing pipeline
that exchanges typed messages with the Python scheduler; it builds as the
PyO3 extension sglang.srt.rust_extensions._server and is used by the Python
launcher when SGLANG_RUST_SERVER=1. It moves latency-sensitive request work
out of Python. It does not replace the Python model scheduler or the CUDA
kernels, and there is no pure-Rust inference engine in this tree. sgl-router
is a load balancer in front of Python engines.

Qwen4 Rust MM bring-up required two fork/local changes. Both are applied by
the scripts in this repository:

1. The Rust MM family allowlist in python/sglang/srt/rust_server/multimodal.py
   omitted qwen4_exp. Startup aborts before binding the port with:

       RuntimeError: SGLANG_RUST_SERVER=1: no Rust MM pipeline for
       model_type='qwen4_exp' (supported: qwen2_5_vl, qwen2_vl, qwen3_5, ...)

   The Python Qwen VL processor already handles qwen4_exp, and the checkpoint
   uses Qwen2VLImageProcessorFast with patch 16, merge 2, temporal 2 and
   mean/std 0.5. Adding qwen4_exp and qwen4 to the qwen_vl family's
   model_types is enough; no Rust kernel code changes. setup-sglang-qwen4.sh
   applies the edit idempotently.

2. The Rust tokenizer prefers tokenizer.json and otherwise reads
   tiktoken.model. Qwen4's native tokenizer is a tiktoken model with
   model_type qwen4_moe, which the Rust loader rejects:

       ValueError: runtime start failed: tokenizer load failed
       (.../tiktoken.model): Unsupported tiktoken model_type 'qwen4_moe'

   The checkpoint ships a HuggingFace tokenizer at
   tokenizer-compat/tokenizer.json. Expose it at the model root with a
   symlink; start-sglang-nvfp4-mtp2.sh creates it when missing:

       ln -s tokenizer-compat/tokenizer.json "$MODEL/tokenizer.json"

Until both changes are in place, set MULTIMODAL=0 (--disable-multimodal) to
serve text-only, which is the launcher default. Unset SGLANG_RUST_SERVER to
keep the vision tower on the Python frontend instead. Text benchmarks are
unaffected by either mode.

### Disk layout and PLE placement

The Spark has three usable mounts:

| Mount | Device | Size | Free at 2026-12-12 | Role |
| --- | --- | ---: | ---: | --- |
| / | nvme0n1p2, internal NVMe | 916 GB | 217 GB | Fast disk. Toolchains, venvs, active models, PLE file |
| /mnt/models | sdb1, OSC PSSD (external) | 953 GB | 478 GB | Bulk model archive |
| /mnt/h3-artifacts | sda, OSC PSSD (external) | 938 GB | 435 GB | Artifacts and backups |

The PLE n-gram table must live on the internal NVMe. SGLang's own help for
--ple-offload-dir says to put the file-backed table on fast local storage,
and for GB10 it recommends backend "file" because pinned host memory comes
out of the same unified pool as the weights. The rules are:

- Model weights: $HOME/models/qwen4-nvfp4 on the internal NVMe,
  about 53 GB, leaving roughly 164 GB free. The external PSSD is the
  fallback if space runs out.
- PLE table: --ple-offload-embedding --ple-offload-backend file
  --ple-offload-dir $HOME/models/qwen4-ple, also on the internal
  NVMe. The file is sparse and reused across restarts.
- Never put the PLE file on /mnt/models or /mnt/h3-artifacts. Those are
  external PSSDs and are slower.
- The llama.cpp path already satisfies this: the target GGUF with
  per_layer_token_embd sits under $HOME/models on the internal NVMe,
  and lazy mode reads it from there.

### Prerequisites

- Disk: about 53 GB for the NVFP4 target plus 10 to 15 GB for the venv. The
  Spark had 229 GB free.
- Rust 1.92 (rust-toolchain.toml) and cargo for the Rust extension.
- HF token not needed; the NVFP4 repo is not gated.

### Install

The v1.0.0 tag is not sufficient for this checkpoint. It defines
_try_load_qwen4_config in hf_transformers/config.py but never calls it, so
AutoConfig sees model_type qwen4_moe first and raises "Transformers does not
recognize this architecture". PR 55182 adds the call at the parse site. The
day-zero build is therefore the PR head:

    git clone --filter=blob:none https://github.com/sgl-project/sglang ~/sglang-1.0
    cd ~/sglang-1.0
    git fetch origin refs/pull/55182/head
    git checkout --detach FETCH_HEAD
    # verified head: a790f5cd1c, 2026-12-10, includes the SM120 BS1 fix
    grep -n _try_load_qwen4_config python/sglang/srt/hf_transformers/config.py
    # expect the definition plus call sites near lines 259 and 342

    python3 -m venv ~/venvs/sglang
    ~/venvs/sglang/bin/pip install -U pip uv
    cd ~/sglang-1.0
    RUSTUP_TOOLCHAIN=1.100.1 ~/venvs/sglang/bin/uv pip install \
      --python ~/venvs/sglang/bin/python --prerelease=allow -e ./python

Installing from source is required for the Rust extension and for the Qwen4
config path. The v1.0.0 release wheel has the same config omission, so do not
use it.

#### What the source build produced, verified 2026-12-12

    sglang 1.0.0
    torch 2.14.1+cu130, cuda 13.0
    NVIDIA GB10 (12, 1)
    rust extension ok
    sgl_kernel: $HOME/venvs/sglang/lib/python3.12/site-packages/sgl_kernel/__init__.py

Capability (12, 1) is sm_121, and torch reports CUDA 13.0, so the wheel
stack matches the Spark. The Rust extension imports through pyo3, so
SGLANG_RUST_SERVER=1 has something to load. Native CUDA paths come from the
sgl_kernel wheel and from flashinfer, which JIT-compiles for the local
architecture; TORCH_CUDA_ARCH_LIST=12.1 in the launcher keeps JIT builds
pointed at sm_121.

### Launcher script

The start script is $HOME/qwen4-fp8-llamacpp/start-qwen4-nvfp4-mtp2-sglang.sh.
It is syntax-checked and executable. It sets SGLANG_RUST_SERVER=1,
TORCH_CUDA_ARCH_LIST=12.1, the official NVFP4 PLE mode, MTP-2 with one step,
native 1M context, and port 30000; it refuses to start if the model or venv is
missing or the port is busy. Tunables are environment variables:

| Variable | Default | Meaning |
| --- | --- | --- |
| PORT | 30000 | HTTP port |
| CTX | 1048576 | context length, native 1M |
| MEM_FRACTION | 0.72 | static memory fraction, raised for 1M FP8 KV |
| STEPS | 1 | MTP steps |
| DRAFTS | 2 | MTP draft tokens, 2 for MTP-2 |
| KV_DTYPE | fp8_e4m3 | 8-bit KV cache |
| PLE_MODE | resident | resident in unified memory; file for file-backed |
| MULTIMODAL | 0 | 0 passes --disable-multimodal, required with the Rust frontend |
| MODEL | ~/models/qwen4-nvfp4 | NVFP4 checkpoint |
| PLE_DIR | ~/models/qwen4-ple | file-backed PLE table, used when PLE_MODE=file |

Run it in the foreground, or redirect it to a log:

    ~/qwen4-fp8-llamacpp/start-qwen4-nvfp4-mtp2-sglang.sh \
      > ~/qwen4-nvfp4-mtp2.log 2>&1

### Download the target

    hf download RadixArk/Qwen4-35B-A3B-NVFP4 \
      --revision b5e5f103d0413640b83981af5b9cb932fd0e6d53 \
      --local-dir $HOME/models/qwen4-nvfp4

Eleven safetensors shards, about 53.3 GB. The MTP layers are present and are
excluded from quantization (mtp* in the ignore list), so MTP-2 runs on BF16
head weights.

### Launch with MTP-2 and the Rust frontend

    SGLANG_RUST_SERVER=1 python3 -m sglang.launch_server \
      --model-path $HOME/models/qwen4-nvfp4 \
      --trust-remote-code \
      --tp-size 1 \
      --disable-multimodal \
      --mem-fraction-static 0.72 \
      --context-length 1048576 \
      --kv-cache-dtype fp8_e4m3 \
      --no-ple-offload-embedding \
      --qsa-indexer-dtype fp8_e4m3 \
      --linear-attn-prefill-backend flashinfer \
      --linear-attn-decode-backend flashinfer \
      --mamba-ssm-dtype bfloat16 \
      --speculative-algorithm NEXTN \
      --speculative-num-steps 1 \
      --speculative-eagle-topk 1 \
      --speculative-num-draft-tokens 2 \
      --reasoning-parser qwen4 \
      --tool-call-parser qwen4 \
      --host 0.0.0.0 --port 30000

This is the cookbook's DGX Spark NVFP4 recipe (section 2.2) with its MTP
3/1/4 replaced by MTP-2 (1/1/2). On NVFP4 the PLE table is about 19 GiB and
the cookbook keeps it resident in the unified pool with
--no-ple-offload-embedding, so no per-token disk reads happen at all; the
weights are read once from the internal NVMe at load. File-backed PLE is the
BF16 recipe, where the table is about 38 GiB.

The PLE_MODE=file path in the launcher remains available if a file-backed
table is required. It writes a sparse table under PLE_DIR on the internal
NVMe and is slower than resident mode.

KV sizing at 1M: 10 full-attention layers, 2 KV heads, head_dim 256. At BF16
that is about 20 KB per token, about 21 GB for the full window; at FP8
(fp8_e4m3) it is about 10.7 GB. SGLang does not implement a Q8_0 KV cache:
its choices are bf16, fp8_e5m2, fp8_e4m3, mxfp8, nvfp4 and fp4_mx_block16.
The 8-bit option is fp8_e4m3. With weights and PLE at about 63 GB, 0.72 of
121 GB gives an 87 GB pool, so 1M FP8 KV fits with room for graphs and
activations. If startup reports an insufficient KV allocation, raise
MEM_FRACTION in 0.02 steps and keep FP8.

The llama.cpp path is the only place a true Q8_0 KV cache exists; it is
enabled with -ctk q8_0 -ctv q8_0 there, and SGLang cannot read GGUF KV
formats.

Sweep num_draft_tokens 2 and 3 and num_steps 1 and 2; MTP-2 is the starting
point, not a measured optimum on this hardware. If the Rust frontend fails to
build, drop SGLANG_RUST_SERVER=1; nothing else in the command changes.

### Verify

- The startup log names the Qwen4Exp model class and loads the MTP head.
- /server_info answers and reports the model path.
- Acceptance and decode come from the same bench_ref harness used for Path A,
  with temperature 0 and thinking off.
- Compare target-only, MTP-2, and MTP-3 before drawing conclusions.

### Known risks

- No one has run SGLang 1.0 on this GB10 yet; aarch64 wheel availability and
  NVFP4 kernel support at sm_121 are unverified here.
- 53 GB of weights plus KV in 121 GB of unified memory leaves limited headroom
  at long context. Start at 40,960 tokens.
- The Rust extension README notes that some crate paths have only passed code
  generation and static checks; if SGLANG_RUST_SERVER=1 misbehaves, the Python
  frontend is the fallback.
- The NVFP4 target is a different weight format from the Q8_0 GGUF. Results
  are not comparable across paths; compare within a path.

## Own NVFP4 quantization

Using the published RadixArk NVFP4 target is not the same as making our own
NVFP4 checkpoint. Quantizing a local fine-tune requires the BF16 or FP8
safetensors source, NVIDIA ModelOpt, a calibration set, and a requantization
and accuracy pass. The 80 GB GGUF on the Spark cannot be used as the source.
That is a separate project, not part of either serving recipe above.

## Build tools and versions

### Host inventory, verified 2026-12-12

| Item | Version | Path or note |
| --- | --- | --- |
| Host | the Spark, DGX Spark GB10 | 121 GB unified, sm_121 |
| OS | Ubuntu 24.04.5 LTS, aarch64 | /etc/os-release |
| Kernel | 6.x Ubuntu GA | uname -r |
| NVIDIA driver | 580.196.07 | nvidia-smi |
| CUDA toolkit | 13.0.88 (V13.0.88) | /usr/local/cuda |
| gcc | 13.3.0 | /usr/bin/gcc |
| cmake | 3.28.3 | /usr/bin/cmake |
| git | system package | /usr/bin/git |
| Python | 3.12.3 | /usr/bin/python3 |
| uv | 0.13.15 aarch64 | ~/venvs/sglang/bin/uv |
| rustup | 1.29.0 (1.29.3 available) | ~/.cargo/bin/rustup |
| rustc | 1.100.1 (20ddd0171, 2026-11-25) | ~/.rustup/toolchains/1.100.1-aarch64-unknown-linux-gnu |
| Disk | 916 GB total, 229 GB free | / on nvme0n1p2 |

Also installed: rustc 1.98.1 as the default stable, and 1.98.0 as an older
toolchain. Rust 1.100.0 was present before this work; 1.100.1 was added for
the SGLang build.

### Rust 1.100.1

SGLang v1.0.0 pins Rust 1.92 in rust/rust-toolchain.toml. The build here
overrides it with the environment variable, which outranks the toolchain
file:

    rustup toolchain install 1.100.1 --profile minimal \
      --component clippy --component rustfmt
    rustc +1.100.1 --version
    # rustc 1.100.1 (20ddd0171 2026-11-25)

    cd ~/sglang-1.0
    RUSTUP_TOOLCHAIN=1.100.1 cargo --version

Edition 2024 needs Rust 1.85 or newer, so 1.100.1 is safely above the floor.
Do not edit rust/rust-toolchain.toml in the checkout; keep the override in
the environment so the pinned file stays clean for comparison.

### Python environment for SGLang

    python3 -m venv ~/venvs/sglang
    ~/venvs/sglang/bin/pip install -U pip uv
    cd ~/sglang-1.0
    RUSTUP_TOOLCHAIN=1.100.1 ~/venvs/sglang/bin/uv pip install \
      --python ~/venvs/sglang/bin/python --prerelease=allow -e ./python

The editable install builds the Rust extension through setuptools-rust and
cargo, and installs the Python runtime: torch 2.14.1, flashinfer cu13 0.7.4,
transformers 5.19.0, and the rest of SGLang 1.0.0. The install log is
~/sglang-install.log. Check it with:

    tail -5 ~/sglang-install.log
    pgrep -af 'uv pip install' || echo install finished

Always pass --python; uv otherwise picks an ambient interpreter instead of
the venv.

### llama.cpp build tools

The same host tools are enough; no Rust is involved. The CUDA target is
sm_121:

    cd ~/llama.cpp-pr33695
    export PATH=/usr/local/cuda/bin:$PATH
    cmake -S . -B build \
      -DGGML_CUDA=ON \
      -DCMAKE_CUDA_ARCHITECTURES=121 \
      -DLLAMA_CURL=OFF \
      -DCMAKE_BUILD_TYPE=Release
    cmake --build build -j20 --target llama-server

Build log: ~/pr33695-build.log. The binary lands in
build/bin/llama-server and reports build 12995 at a659fb2.

If starting from a bare Ubuntu 24.04 aarch64 image, install build-essential,
cmake, git, python3-venv and curl first. LLAMA_CURL=OFF removes the libcurl
dependency.

### Verification checklist

- rustc +1.100.1 --version prints 1.100.1.
- RUSTUP_TOOLCHAIN=1.100.1 cargo --version runs inside ~/sglang-1.0.
- The venv reports torch with CUDA 13: ~/venvs/sglang/bin/python -c
  "import torch; print(torch.__version__, torch.version.cuda)".
- sglang imports: ~/venvs/sglang/bin/python -c "import sglang; print(sglang.__version__)".
- The Rust extension imports: ~/venvs/sglang/bin/python -c
  "from sglang.srt.rust_extensions._server import Server; print('rust ok')".
- llama-server --version prints build 12995 at a659fb2.
- nvidia-smi reports GB10, driver 580.196.07.

### Troubleshooting

- cargo still reports 1.92: the checkout's rust-toolchain.toml is winning.
  Export RUSTUP_TOOLCHAIN=1.100.1 in the same shell as the build, and confirm
  with rustup show active-toolchain.
- torch resolves as a CPU build: the pyproject configures a cu134 index;
  check torch.version.cuda. On aarch64 some optional wheels (torchcodec) are
  deliberately skipped by the pyproject.
- flashinfer or CUDA kernel build errors on sm_121: this is the unverified
  part of the SGLang path on GB10. Capture the log before changing flags.
- A pure-Rust server is not available. sglang-server is a PyO3 extension and
  HTTP frontend; the scheduler and kernels remain Python. sgl-router is a
  separate load balancer binary, not an inference engine.

## agy advice status

- p_min sweep at n_max 7: measured. Best at 0.5; 0.7 overshoots.
- BF16 re-convert as a precision ceiling: deferred; acceptance is already
  81 percent after the tap fix.
- Draft-private Q2_K output head: dropped at the operator's request.
- CUDA graph audit, anchor-row skip, conv fusion: open, unmeasured.
- Concurrency 2 to 3 and temperature above zero: open, unmeasured.
- Stop criterion from agy: measure target verify time at M=6 and M=8 before
  more drafter work. Not yet measured.

## Licensing

The RadixArk DFlash2 repository carries Apache-2.0 (LICENSE file and the
model card tag as of revision 162f0a5), which supersedes the older local note
that claimed no licence. The Qwen4-35B-A3B NVFP4 repository is Apache-2.0.
llama.cpp and SGLang are MIT and Apache-2.0 respectively. Check the Unsloth
MTP head licence separately if it is redistributed.
