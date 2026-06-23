"""
Generate portfolio charts from visuals/exploration_data.json
Run: pip install matplotlib && python scripts/generate_charts.py
"""
import json
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import matplotlib.ticker as mticker
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
DATA_PATH = ROOT / "visuals" / "exploration_data.json"
OUT_DIR = ROOT / "visuals"

COLORS = {
    "revenue": "#2E86AB",
    "cogs": "#E94F37",
    "gross": "#44AF69",
    "selling": "#F4A261",
    "logistics": "#9B5DE5",
    "net": "#1B998B",
    "star": "#2EC4B6",
    "cash_cow": "#FFBF69",
    "question": "#CBF3F0",
    "dog": "#D62828",
}


def load_data():
    with open(DATA_PATH, encoding="utf-8") as f:
        return json.load(f)


def millions(x):
    return x / 1_000_000


def chart_waterfall(data):
    w = data["waterfall"]
    gross_rev = w["gross_revenue"]
    cogs = w["total_cogs"]
    gross_profit = w["gross_profit"]
    selling = w["total_selling"]
    logistics = w["total_logistics"]
    net_profit = w["net_profit"]

    labels = [
        "Gross\nRevenue",
        "COGS",
        "Gross\nProfit",
        "Selling\nExpense",
        "Logistics\nExpense",
        "Net\nProfit",
    ]
    # Waterfall steps: start, subtract, subtotal, subtract, subtract, end
    measures = ["absolute", "relative", "total", "relative", "relative", "total"]
    values = [gross_rev, -cogs, gross_profit, -selling, -logistics, net_profit]

    fig, ax = plt.subplots(figsize=(12, 7))
    running = 0
    bar_colors = []
    bottoms = []
    heights = []

    for i, (val, measure) in enumerate(zip(values, measures)):
        if measure == "absolute":
            bottoms.append(0)
            heights.append(val)
            running = val
            bar_colors.append(COLORS["revenue"])
        elif measure == "relative":
            if val < 0:
                running += val
                bottoms.append(running)
                heights.append(-val)
            else:
                bottoms.append(running)
                heights.append(val)
                running += val
            bar_colors.append(COLORS["cogs"] if i == 1 else COLORS["selling"] if i == 3 else COLORS["logistics"])
        else:  # total
            bottoms.append(0)
            heights.append(val)
            bar_colors.append(COLORS["gross"] if i == 2 else COLORS["net"])

    x = np.arange(len(labels))
    ax.bar(x, heights, bottom=bottoms, color=bar_colors, edgecolor="white", linewidth=1.2, width=0.55)

    for i, (b, h) in enumerate(zip(bottoms, heights)):
        label_y = b + h / 2
        ax.text(i, label_y, f"${millions(h if measures[i] != 'relative' else h):,.0f}M",
                ha="center", va="center", fontsize=10, fontweight="bold", color="white")

    ax.set_xticks(x)
    ax.set_xticklabels(labels, fontsize=11)
    ax.set_ylabel("USD (Millions implied in labels)", fontsize=11)
    ax.set_title("The Profitability Leak — Profit Bridge (Jan–May 2018)", fontsize=14, fontweight="bold", pad=16)
    ax.yaxis.set_major_formatter(mticker.FuncFormatter(lambda v, _: f"${millions(v):,.0f}M"))
    ax.spines[["top", "right"]].set_visible(False)
    ax.grid(axis="y", alpha=0.3)

    net_margin = net_profit / gross_rev * 100
    ax.text(0.98, 0.95, f"Net margin: {net_margin:.1f}%\nLogistics = 8% proxy\nCOGS from product_class tiers",
            transform=ax.transAxes, ha="right", va="top", fontsize=9,
            bbox=dict(boxstyle="round", facecolor="#f5f5f5", alpha=0.9))

    fig.tight_layout()
    fig.savefig(OUT_DIR / "waterfall_profit_bridge.png", dpi=150, bbox_inches="tight")
    plt.close(fig)


def chart_pareto(data):
    rows = data["pareto_top30"][:20]
    names = [r["product_name"][:22] + ("…" if len(r["product_name"]) > 22 else "") for r in rows]
    profits = [r["sku_profit"] for r in rows]
    cum_pct = [r["cum_pct"] for r in rows]
    summary = data["pareto_summary"]

    fig, ax1 = plt.subplots(figsize=(14, 7))
    x = np.arange(len(names))
    bars = ax1.bar(x, [millions(p) for p in profits], color=COLORS["revenue"], alpha=0.85, label="SKU Profit ($M)")
    ax1.set_ylabel("SKU Profit ($M)", color=COLORS["revenue"])
    ax1.set_xlabel("Product (Top 20 by Profit)")
    ax1.set_xticks(x)
    ax1.set_xticklabels(names, rotation=45, ha="right", fontsize=9)

    ax2 = ax1.twinx()
    ax2.plot(x, cum_pct, color=COLORS["dog"], marker="o", linewidth=2.5, label="Cumulative %")
    ax2.axhline(80, color="gray", linestyle="--", alpha=0.7, label="80% threshold")
    ax2.set_ylabel("Cumulative Profit %", color=COLORS["dog"])
    ax2.set_ylim(0, 105)

    title = (f"Pareto Analysis — Top 20 SKUs | "
             f"{summary['skus_for_80pct_profit']} SKUs = 80% profit | "
             f"{summary['burden_skus']} burden SKUs")
    ax1.set_title(title, fontsize=13, fontweight="bold", pad=12)
    ax1.spines[["top"]].set_visible(False)
    fig.tight_layout()
    fig.savefig(OUT_DIR / "pareto_sku_profit.png", dpi=150, bbox_inches="tight")
    plt.close(fig)


def chart_bcg(data):
    skus = data["bcg_skus"]
    counts = data["bcg_counts"]

    fig, axes = plt.subplots(1, 2, figsize=(16, 7), gridspec_kw={"width_ratios": [2.2, 1]})

    quad_colors = {
        "Star": COLORS["star"],
        "Cash Cow": COLORS["cash_cow"],
        "Question Mark": COLORS["question"],
        "Dog": COLORS["dog"],
    }

    ax = axes[0]
    for q, color in quad_colors.items():
        subset = [s for s in skus if s["bcg_quadrant"] == q]
        if not subset:
            continue
        sizes = np.clip([max(s["sku_profit"], 1) for s in subset], 1, None)
        sizes = 30 + 300 * (sizes / max(sizes))
        ax.scatter(
            [s["rel_share"] for s in subset],
            [s["growth_pct"] for s in subset],
            s=sizes,
            c=color,
            alpha=0.55,
            label=f"{q} ({len(subset)})",
            edgecolors="white",
            linewidths=0.5,
        )

    med_share = np.median([s["rel_share"] for s in skus])
    med_growth = np.median([s["growth_pct"] for s in skus])
    ax.axvline(med_share, color="gray", linestyle="--", alpha=0.6)
    ax.axhline(med_growth, color="gray", linestyle="--", alpha=0.6)
    ax.set_xlabel("Relative Share Index (units vs. category avg)")
    ax.set_ylabel("Unit Growth % (last vs. first month)")
    ax.set_title("BCG Matrix — SKU Portfolio Position", fontweight="bold")
    ax.legend(loc="upper right", fontsize=9)
    ax.spines[["top", "right"]].set_visible(False)

    ax2 = axes[1]
    labels = list(counts.keys())
    vals = [counts[k] for k in labels]
    colors = [quad_colors.get(k, "#999") for k in labels]
    ax2.barh(labels, vals, color=colors, edgecolor="white")
    ax2.set_xlabel("SKU Count")
    ax2.set_title("Quadrant Distribution", fontweight="bold")
    for i, v in enumerate(vals):
        ax2.text(v + 1, i, str(v), va="center", fontsize=10)
    ax2.spines[["top", "right"]].set_visible(False)

    fig.suptitle("Strategic Focus — BCG Portfolio Matrix", fontsize=14, fontweight="bold", y=1.02)
    fig.tight_layout()
    fig.savefig(OUT_DIR / "bcg_matrix_skus.png", dpi=150, bbox_inches="tight")
    plt.close(fig)


def chart_rationalization_scatter(data):
    skus = data["bcg_skus"]
    fig, ax = plt.subplots(figsize=(11, 8))
    quad_colors = {
        "Star": COLORS["star"],
        "Cash Cow": COLORS["cash_cow"],
        "Question Mark": COLORS["question"],
        "Dog": COLORS["dog"],
    }
    for q, color in quad_colors.items():
        subset = [s for s in skus if s["bcg_quadrant"] == q]
        if not subset:
            continue
        vol = [s["sku_units"] for s in subset]
        margin = [s["sku_profit"] / max(s["sku_units"] * 1.0, 1) for s in subset]
        ax.scatter(vol, margin, c=color, alpha=0.5, s=40, label=q, edgecolors="none")

    ax.set_xscale("log")
    ax.set_xlabel("Volume (units sold, log scale)")
    ax.set_ylabel("Profit per Unit ($)")
    ax.set_title("SKU Rationalization — Volume vs. Unit Profit", fontweight="bold", pad=12)
    ax.legend(title="BCG Quadrant")
    ax.spines[["top", "right"]].set_visible(False)
    ax.grid(alpha=0.3)
    fig.tight_layout()
    fig.savefig(OUT_DIR / "sku_rationalization_scatter.png", dpi=150, bbox_inches="tight")
    plt.close(fig)


def chart_cohort(data):
    rows = data["cohort"]
    cohorts = sorted({r["cohort_month"][:10] for r in rows})
    fig, ax = plt.subplots(figsize=(12, 7))
    cmap = plt.cm.viridis(np.linspace(0.15, 0.9, len(cohorts)))

    for i, cohort in enumerate(cohorts):
        subset = sorted(
            [r for r in rows if r["cohort_month"].startswith(cohort)],
            key=lambda x: x["months_since"],
        )
        ax.plot(
            [r["months_since"] for r in subset],
            [r["return_rate_pct"] for r in subset],
            marker="o",
            label=cohort,
            color=cmap[i],
            linewidth=2,
        )

    ax.axhline(30, color="green", linestyle="--", alpha=0.5, label="Strong (30%)")
    ax.axhline(15, color="red", linestyle="--", alpha=0.5, label="Weak (15%)")
    ax.set_xlabel("Months Since First Purchase")
    ax.set_ylabel("Return Rate %")
    ax.set_title("Customer Cohort Retention — Return Rate by Acquisition Month", fontweight="bold")
    ax.legend(loc="upper right", fontsize=8, ncol=2)
    ax.spines[["top", "right"]].set_visible(False)
    ax.grid(alpha=0.3)
    fig.tight_layout()
    fig.savefig(OUT_DIR / "cohort_return_curves.png", dpi=150, bbox_inches="tight")
    plt.close(fig)


def chart_regional_margin(data):
    rows = data["cities_top20"]
    names = [r["city_name"] for r in rows]
    margins = [r["net_margin_pct"] for r in rows]
    revenues = [r["city_revenue"] for r in rows]
    avg_margin = np.mean(margins)

    fig, ax = plt.subplots(figsize=(14, 7))
    colors = [COLORS["dog"] if m < avg_margin else COLORS["star"] for m in margins]
    ax.barh(names[::-1], margins[::-1], color=colors[::-1], edgecolor="white")
    ax.axvline(avg_margin, color="gray", linestyle="--", label=f"Avg margin {avg_margin:.1f}%")
    ax.set_xlabel("Net Margin %")
    ax.set_title("Regional Margin — Top 20 Cities by Revenue", fontweight="bold")
    ax.legend()
    ax.spines[["top", "right"]].set_visible(False)
    fig.tight_layout()
    fig.savefig(OUT_DIR / "regional_margin_heatmap.png", dpi=150, bbox_inches="tight")
    plt.close(fig)


def main():
    data = load_data()
    chart_waterfall(data)
    chart_pareto(data)
    chart_bcg(data)
    chart_rationalization_scatter(data)
    chart_cohort(data)
    chart_regional_margin(data)
    print("Charts saved to", OUT_DIR)


if __name__ == "__main__":
    main()
