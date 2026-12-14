#!/usr/bin/env python3
"""Render the two Swift speed charts from the sweep CSVs, matching the card style.

The prefill series uses the left axis in tokens per second, the generation
series the right axis, exactly as the original charts did.

Usage: plot-sweep.py <ctx.csv> <promessi.csv> <out-dir>
"""
import csv
import sys

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.lines import Line2D

CTX_TITLE = "Swift-Qwen4 35B A3B FP8 Q8_0 DFlash2 Q8 q8_0 QSA GB10 Spark t/s"
PRO_TITLE = "Swift-Qwen4 35B A3B FP8 Q8_0 DFlash2 Promessi Sposi prose t/s"


def load(path):
    xs, pre, gen = [], [], []
    with open(path, encoding="utf-8") as f:
        for row in csv.DictReader(f):
            xs.append(int(row["ctx_tokens"]))
            pre.append(float(row["prefill_tps"]))
            gen.append(float(row["gen_tps"]))
    return xs, pre, gen


def render(csv_path, title, out_path, pre_top=2500):
    xs, pre, gen = load(csv_path)
    fig, ax = plt.subplots(figsize=(9.6, 5.4), dpi=100)
    ax2 = ax.twinx()

    ax.plot(xs, pre, color="#1f77b4", linewidth=2)
    ax2.plot(xs, gen, color="#d62728", linewidth=2)

    ax.set_ylim(0, pre_top)
    ax2.set_ylim(0, max(gen) * 1.15)
    ax.set_xlim(0, max(xs) * 1.05)

    ax.set_title(title, fontsize=15, fontweight="bold")
    ax.set_xlabel("ctx size")
    ax.set_ylabel("prefill t/s")
    ax2.set_ylabel("generation t/s")

    ax.set_xticks([0, 20000, 40000, 60000, 80000, 100000])
    ax.set_xticklabels(["0", "20k", "40k", "60k", "80k", "100k"])
    ax.set_yticks([0, 500, 1000, 1500, 2000, 2500])
    ax.set_yticklabels(["0", "500", "1k", "1.5k", "2k", "2.5k"])

    ax.grid(True, color="0.9")
    ax.set_axisbelow(True)

    handles = [
        Line2D([], [], color="#1f77b4", marker="s", linestyle="None", markersize=7, label="prefill"),
        Line2D([], [], color="#d62728", marker="s", linestyle="None", markersize=7, label="generation"),
    ]
    ax.legend(handles=handles, loc="upper right", fontsize=11)

    fig.tight_layout()
    for ext in ("png", "svg"):
        fig.savefig(f"{out_path}.{ext}", bbox_inches="tight")
    plt.close(fig)
    print(f"wrote {out_path}.png and {out_path}.svg")


if __name__ == "__main__":
    ctx_csv, pro_csv, out_dir = sys.argv[1], sys.argv[2], sys.argv[3].rstrip("/")
    render(ctx_csv, CTX_TITLE, f"{out_dir}/swift_ctx")
    render(pro_csv, PRO_TITLE, f"{out_dir}/swift_promessi")
