"""Charts for the README, read straight from the warehouse marts.

Usage:
    pip install pandas sqlalchemy psycopg2-binary matplotlib
    python src/make_charts.py          # docker default: localhost:55433
"""

import os
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd
from sqlalchemy import create_engine

URL = os.getenv("DATABASE_URL", "postgresql+psycopg2://postgres:postgres@localhost:55433/olist")
IMAGES = Path(__file__).resolve().parents[1] / "images"
BLUE, GREY, RED = "#1f4e8c", "#9aa5b1", "#c0392b"

plt.rcParams.update({"axes.spines.top": False, "axes.spines.right": False, "font.size": 10})


def main() -> None:
    IMAGES.mkdir(exist_ok=True)
    eng = create_engine(URL)

    # 1. review vs delay
    r = pd.read_sql("SELECT * FROM marts.review_vs_delay", eng)
    labels = [s.split(". ", 1)[1] for s in r["delay_bucket"]]
    fig, ax = plt.subplots(figsize=(7, 3.8))
    bars = ax.bar(labels, r["pct_bad_reviews"], color=[BLUE] + [RED] * (len(r) - 1))
    ax.bar_label(bars, fmt="%.0f%%", padding=3)
    ax.set_ylabel("% of reviews with 1-2 stars")
    ax.set_title("Late deliveries destroy customer satisfaction", loc="left", fontweight="bold")
    for i, (n, s) in enumerate(zip(r["orders"], r["avg_review"])):
        ax.text(i, 2, f"avg {s:.1f}★\n{n:,} orders", ha="center", color="white", fontsize=8)
    ax.set_ylim(0, 90)
    fig.tight_layout(); fig.savefig(IMAGES / "review_vs_delay.png", dpi=140); plt.close(fig)

    # 2. monthly GMV (complete months only)
    m = pd.read_sql("SELECT * FROM marts.monthly_sales", eng)
    m = m[(m["year_month"] >= "2017-01") & (m["year_month"] <= "2018-08")]
    fig, ax = plt.subplots(figsize=(8, 3.6))
    ax.plot(pd.to_datetime(m["year_month"]), m["gmv"] / 1e3, color=BLUE, lw=2, marker="o", ms=3)
    peak = m.loc[m["gmv"].idxmax()]
    ax.annotate(f"Black Friday {peak['year_month']}\nR$ {peak['gmv']/1e6:.2f}M",
                (pd.to_datetime(peak["year_month"]), peak["gmv"] / 1e3),
                xytext=(-160, -40), textcoords="offset points", arrowprops=dict(arrowstyle="-", color=GREY))
    ax.set_ylabel("GMV (R$ thousand)")
    ax.set_title("Monthly GMV, Jan 2017 – Aug 2018", loc="left", fontweight="bold")
    fig.tight_layout(); fig.savefig(IMAGES / "monthly_gmv.png", dpi=140); plt.close(fig)

    # 3. delivery time by state
    s = pd.read_sql("SELECT * FROM marts.delivery_by_state ORDER BY avg_delivery_days", eng)
    fig, ax = plt.subplots(figsize=(7, 6))
    ax.barh(s["state"], s["avg_delivery_days"], color=BLUE, label="actual")
    ax.scatter(s["avg_promised_days"], s["state"], color=GREY, zorder=3, s=18, label="promised")
    ax.set_xlabel("days from purchase")
    ax.set_title("Delivery time by customer state", loc="left", fontweight="bold")
    ax.legend(frameon=False, loc="lower right")
    fig.tight_layout(); fig.savefig(IMAGES / "delivery_by_state.png", dpi=140); plt.close(fig)
    print(f"Charts saved to {IMAGES}")


if __name__ == "__main__":
    main()
