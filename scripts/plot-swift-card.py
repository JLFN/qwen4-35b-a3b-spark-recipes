#!/usr/bin/env python3
"""Render the two Swift card charts.

Top panel: prefill and generation tok/s (left and right axis).
Bottom panel: DFlash2 draft acceptance in percent.
X axis is prompt length in tokens on a log scale.

Usage:
    /tmp/mplvenv/bin/python plot-swift-card.py

Data comes from the CSVs in the artifacts directory, which are the values
recorded by the probes; the only manual entry is the 1M point, measured in
its own probe and marked as such on the chart.
"""

import csv
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.ticker import FixedLocator, FuncFormatter

ART = Path(__file__).resolve().parent.parent / "artifacts" / "swift-hf-20261213"

BLUE = "#1f5fa8"
RED = "#c0392b"
GREEN = "#2e7d32"
GREY = "#5a5a5a"


def load(name):
    with open(ART / name, newline="", encoding="utf-8") as f:
        return [
            {
                "ctx": int(r["ctx_tokens"]),
                "prefill": float(r["prefill_tps"]),
                "gen": float(r["gen_tps"]),
                "accept": float(r["accept_pct"]),
                "note": r.get("note", ""),
            }
            for r in csv.DictReader(f)
        ]


def kfmt(value, _pos=None):
    if value >= 1_000_000:
        return f"{value / 1_000_000:.0f}M"
    if value >= 1000:
        return f"{value / 1000:.0f}k"
    return f"{value:.0f}"


def render(rows, title, pre_limits, gen_limits, acc_limits, ticks, out_stem,
           mark_last_repeats=False):
    xs = [r["ctx"] for r in rows]
    pre = [r["prefill"] for r in rows]
    gen = [r["gen"] for r in rows]
    acc = [r["accept"] for r in rows]

    fig, (top, bottom) = plt.subplots(
        2, 1, figsize=(11, 8), sharex=True,
        gridspec_kw={"height_ratios": [2.0, 1.05], "hspace": 0.12},
    )

    top.plot(xs[:-1] if mark_last_repeats else xs,
             pre[:-1] if mark_last_repeats else pre,
             color=BLUE, marker="o", markersize=6, linewidth=2, label="prefill, tok/s")
    top.plot(xs[:-1] if mark_last_repeats else xs,
             gen[:-1] if mark_last_repeats else gen,
             color=RED, marker="s", markersize=5, linewidth=2, label="generation, tok/s")
    if mark_last_repeats:
        top.plot([xs[-1]], [pre[-1]], color=BLUE, marker="D", markersize=7,
                 markerfacecolor="white", markeredgewidth=2, linestyle="none")
        top.plot([xs[-1]], [gen[-1]], color=RED, marker="D", markersize=7,
                 markerfacecolor="white", markeredgewidth=2, linestyle="none")
        top.annotate("1M prefill, book repeated four times",
                     xy=(xs[-1], pre[-1]), xytext=(-190, 22),
                     textcoords="offset points", fontsize=9, color=GREY,
                     arrowprops=dict(arrowstyle="-", color=GREY, linewidth=0.8))

    top.set_ylabel("prefill tok/s", color=BLUE)
    top.tick_params(axis="y", labelcolor=BLUE)
    top.set_ylim(*pre_limits)
    top.grid(True, which="major", axis="both", alpha=0.25)

    top_gen = top.twinx()
    top_gen.plot(xs[:-1] if mark_last_repeats else xs,
                 gen[:-1] if mark_last_repeats else gen,
                 color=RED, marker="s", markersize=5, linewidth=2)
    top_gen.set_ylabel("generation tok/s", color=RED)
    top_gen.tick_params(axis="y", labelcolor=RED)
    top_gen.set_ylim(*gen_limits)

    bottom.plot(xs, acc, color=GREEN, marker="o", markersize=6, linewidth=2)
    for x, y in zip(xs, acc):
        bottom.annotate(f"{y:.0f}%", (x, y), textcoords="offset points",
                        xytext=(0, 9), ha="center", fontsize=8, color=GREEN)
    bottom.set_ylabel("draft acceptance, %", color=GREEN)
    bottom.tick_params(axis="y", labelcolor=GREEN)
    bottom.set_ylim(*acc_limits)
    bottom.set_xscale("log")
    bottom.xaxis.set_major_locator(FixedLocator(ticks))
    bottom.xaxis.set_major_formatter(FuncFormatter(kfmt))
    bottom.xaxis.set_minor_formatter(FuncFormatter(lambda v, p: ""))
    bottom.set_xlabel("prompt length, tokens (log scale)")
    bottom.grid(True, which="major", axis="both", alpha=0.25)

    top.set_title(title, fontsize=14, fontweight="bold")
    top.legend(loc="upper left", fontsize=9, frameon=True)
    fig.text(0.5, 0.015,
             "top: prefill and generation, left and right axis;  bottom: DFlash2 acceptance",
             ha="center", fontsize=9, color=GREY)

    fig.subplots_adjust(left=0.10, right=0.90, top=0.91, bottom=0.08)
    for ext in ("png", "svg"):
        fig.savefig(ART / f"{out_stem}.{ext}", dpi=160)
    plt.close(fig)


def main():
    render(
        load("swift_ctx.csv"),
        "Swift-Qwen4-35B-A3B Q8_0 on DGX Spark: code context sweep",
        pre_limits=(1650, 2150), gen_limits=(75, 145), acc_limits=(70, 100),
        ticks=[1875, 7067, 27781, 112096],
        out_stem="swift_ctx",
    )
    render(
        load("swift_promessi.csv"),
        "Swift-Qwen4-35B-A3B Q8_0 on DGX Spark: Promessi Sposi continuation",
        pre_limits=(700, 2350), gen_limits=(0, 62), acc_limits=(15, 85),
        ticks=[2073, 8449, 34831, 991329],
        out_stem="swift_promessi", mark_last_repeats=True,
    )
    print("wrote", ART / "swift_ctx.png", "and", ART / "swift_promessi.png")


if __name__ == "__main__":
    main()
