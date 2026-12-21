"""Plot held-out 2025 calendar-model predictions against NESO PV estimates."""

import csv
import datetime as dt
import json
from collections import defaultdict
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.dates as mdates
import matplotlib.pyplot as plt
import numpy as np


HERE = Path(__file__).resolve().parent
DATA = HERE / "data"
SOURCE = DATA / "calendar_reconstruction_2025.csv"
SUMMARY = DATA / "performance_by_month_2025.csv"


def load():
    with SOURCE.open(newline="") as handle:
        rows = list(csv.DictReader(handle))
    dates = np.array([r["settlement_date"] for r in rows])
    actual = np.array([float(r["estimated_outturn_mw"]) for r in rows])
    predicted = np.array([float(r["calendar_model_mw"]) for r in rows])
    return dates, actual, predicted


def scatter_plot(actual, predicted, active):
    fig, ax = plt.subplots(figsize=(7.5, 6.7), layout="constrained")
    hb = ax.hexbin(
        actual[active] / 1000, predicted[active] / 1000,
        gridsize=55, mincnt=1, bins="log", cmap="viridis"
    )
    lim = max(np.max(actual[active]), np.max(predicted[active])) / 1000
    ax.plot([0, lim], [0, lim], "--", color="firebrick", lw=1.5, label="Perfect match")
    ax.set(xlim=(0, lim), ylim=(0, lim), xlabel="NESO estimated outturn (GW)",
           ylabel="Calendar model (GW)", title="2025 held-out half-hour PV output")
    ax.grid(alpha=0.2)
    ax.legend(loc="upper left")
    cbar = fig.colorbar(hb, ax=ax)
    cbar.set_label("Half-hour periods (log scale)")
    fig.savefig(DATA / "model_vs_outturn_scatter_2025.png", dpi=180)
    plt.close(fig)


def monthly_plot(dates, actual, predicted, active):
    months = np.array([int(date[5:7]) for date in dates])
    metrics = []
    for month in range(1, 13):
        keep = active & (months == month)
        error = predicted[keep] - actual[keep]
        metrics.append((month, keep.sum(), np.mean(np.abs(error)) / 1000,
                        np.mean(error) / 1000,
                        np.sqrt(np.mean(error ** 2)) / 1000))
    with SUMMARY.open("w", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(("month", "active_periods", "mae_gw", "bias_gw", "rmse_gw"))
        for row in metrics:
            writer.writerow((int(row[0]), int(row[1]), *[round(x, 4) for x in row[2:]]))
    values = np.array(metrics)
    fig, axes = plt.subplots(2, 1, figsize=(9, 6.5), sharex=True,
                             layout="constrained")
    axes[0].bar(values[:, 0], values[:, 2], color="#2868aa", width=0.7)
    axes[0].set(ylabel="Daylight MAE (GW)",
                title="2025 monthly reconstruction error")
    axes[1].bar(values[:, 0], values[:, 3], color="#d77a2a", width=0.7)
    axes[1].axhline(0, color="black", lw=0.8)
    axes[1].set(xlabel="Month", ylabel="Bias (GW)\nmodel − outturn",
                xticks=range(1, 13))
    for ax in axes:
        ax.grid(axis="y", alpha=0.25)
        ax.set_axisbelow(True)
    fig.savefig(DATA / "monthly_errors_2025.png", dpi=180)
    plt.close(fig)
    return metrics


def daily_energy_plot(dates, actual, predicted):
    totals = defaultdict(lambda: [0.0, 0.0])
    for date, a, p in zip(dates, actual, predicted):
        totals[date][0] += a * 0.5 / 1000  # GWh
        totals[date][1] += p * 0.5 / 1000
    day_keys = sorted(totals)
    x = [dt.date.fromisoformat(day) for day in day_keys]
    a = np.array([totals[day][0] for day in day_keys])
    p = np.array([totals[day][1] for day in day_keys])
    fig, axes = plt.subplots(2, 1, figsize=(11, 6.5), sharex=True,
                             layout="constrained", height_ratios=(2, 1))
    axes[0].plot(x, a, color="#2868aa", alpha=0.7, lw=0.9, label="Estimated outturn")
    axes[0].plot(x, p, color="#d77a2a", alpha=0.8, lw=0.9, label="Calendar model")
    axes[0].set(ylabel="Daily PV energy (GWh)", title="2025 daily PV energy")
    axes[0].legend(loc="upper right")
    axes[1].bar(x, p - a, width=1.0, color="#6b7790")
    axes[1].axhline(0, color="black", lw=0.8)
    axes[1].set(ylabel="Model − outturn\n(GWh/day)", xlabel="2025 date")
    axes[1].xaxis.set_major_locator(mdates.MonthLocator())
    axes[1].xaxis.set_major_formatter(mdates.DateFormatter("%b"))
    for ax in axes:
        ax.grid(axis="y", alpha=0.22)
        ax.set_axisbelow(True)
    fig.savefig(DATA / "daily_energy_2025.png", dpi=180)
    plt.close(fig)
    return a, p


def main():
    dates, actual, predicted = load()
    active = (actual > 100) | (predicted > 100)
    scatter_plot(actual, predicted, active)
    monthly = monthly_plot(dates, actual, predicted, active)
    daily_actual, daily_predicted = daily_energy_plot(dates, actual, predicted)
    error = predicted[active] - actual[active]
    summary = {
        "active_periods": int(active.sum()),
        "active_mae_gw": round(float(np.mean(np.abs(error)) / 1000), 3),
        "active_rmse_gw": round(float(np.sqrt(np.mean(error ** 2)) / 1000), 3),
        "active_bias_gw": round(float(np.mean(error) / 1000), 3),
        "active_overprediction_gt_2gw_fraction": round(
            float(np.mean(error > 2000)), 4
        ),
        "daily_energy_mae_gwh": round(
            float(np.mean(np.abs(daily_predicted - daily_actual))), 3
        ),
        "worst_mae_month": int(max(monthly, key=lambda row: row[2])[0]),
    }
    (DATA / "performance_summary_2025.json").write_text(
        json.dumps(summary, indent=2) + "\n"
    )
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
