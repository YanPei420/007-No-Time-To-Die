"""Plot empirical gas-dispatch features and a 2025 distribution check."""

import csv
import json
from collections import defaultdict
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt

HERE = Path(__file__).resolve().parent / "data"


def load(name):
    with (HERE / name).open(newline="") as handle:
        return list(csv.DictReader(handle))


def quantile(values, p):
    values = sorted(values)
    pos = (len(values) - 1) * p
    lo = int(pos)
    return values[lo] + (pos - lo) * (values[min(lo + 1, len(values) - 1)] - values[lo])


daily = load("thermal_daily_features_2023_2025.csv")
half = load("thermal_halfhour_2023_2025.csv")
train = [r for r in daily if int(r["year"]) <= 2024]
test = [r for r in daily if int(r["year"]) == 2025]
month_stats = {}
for m in range(1, 13):
    a = [float(r["ccgt_energy_mwh"]) / 1000 for r in train if int(r["month"]) == m]
    b = [float(r["ccgt_energy_mwh"]) / 1000 for r in test if int(r["month"]) == m]
    month_stats[m] = {
        "train_median_gwh": quantile(a, .5),
        "train_p10_gwh": quantile(a, .1),
        "train_p90_gwh": quantile(a, .9),
        "test_median_gwh": quantile(b, .5),
        "test_p10_gwh": quantile(b, .1),
        "test_p90_gwh": quantile(b, .9),
        "test_days_in_train_p10_p90_fraction": sum(quantile(a, .1) <= x <= quantile(a, .9) for x in b) / len(b),
    }
fig, ax = plt.subplots(figsize=(10, 4.6))
months = list(month_stats)
ax.fill_between(months, [month_stats[m]["train_p10_gwh"] for m in months],
                [month_stats[m]["train_p90_gwh"] for m in months], alpha=.2, label="2023–24 10–90%")
ax.plot(months, [month_stats[m]["train_median_gwh"] for m in months], "o-", label="2023–24 median")
ax.plot(months, [month_stats[m]["test_median_gwh"] for m in months], "s-", label="2025 median")
ax.set(xlabel="Month", ylabel="CCGT daily energy (GWh)", xticks=months,
       title="GB CCGT daily energy: historical feature distribution")
ax.grid(alpha=.25)
ax.legend()
fig.tight_layout()
fig.savefig(HERE / "ccgt_monthly_energy.png", dpi=170)
plt.close(fig)

by_month_period = defaultdict(list)
for row in half:
    if row["date"][:4] in ("2023", "2024"):
        by_month_period[int(row["month"]), int(row["period"])].append(int(row["ccgt_mw"]) / 1000)
fig, axes = plt.subplots(1, 2, figsize=(12, 4.5), sharey=True)
for ax, month, label in zip(axes, (1, 7), ("January", "July")):
    p10 = [quantile(by_month_period[month, p], .1) for p in range(1, 49)]
    p50 = [quantile(by_month_period[month, p], .5) for p in range(1, 49)]
    p90 = [quantile(by_month_period[month, p], .9) for p in range(1, 49)]
    ax.fill_between(range(1, 49), p10, p90, alpha=.2, label="2023–24 10–90%")
    ax.plot(range(1, 49), p50, label="2023–24 median")
    held = [r for r in half if r["date"] == f"2025-{month:02d}-15"]
    ax.plot([int(r["period"]) for r in held], [int(r["ccgt_mw"]) / 1000 for r in held],
            label="2025-" + f"{month:02d}-15")
    ax.set(xlabel="Settlement period", title=label, xlim=(1, 48))
    ax.grid(alpha=.25)
axes[0].set_ylabel("CCGT output (GW)")
axes[1].legend(fontsize=8)
fig.tight_layout()
fig.savefig(HERE / "ccgt_intraday_examples.png", dpi=170)
plt.close(fig)

summary = {
    "2025_daily_energy_within_train_month_p10_p90_fraction":
        sum(month_stats[int(r["month"])]["train_p10_gwh"] <= float(r["ccgt_energy_mwh"]) / 1000
            <= month_stats[int(r["month"])]["train_p90_gwh"] for r in test) / len(test),
    "monthly": month_stats,
    "interpretation": "Descriptive distribution check, not a forecast or plant-dynamics calibration.",
}
(HERE / "thermal_distribution_check_2025.json").write_text(json.dumps(summary, indent=2) + "\n")
print(json.dumps({"2025_coverage": summary["2025_daily_energy_within_train_month_p10_p90_fraction"]}, indent=2))
