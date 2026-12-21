"""Check whether day-to-day amplitude explains PV reconstruction error.

The daily multiplier is fitted to that same day's outturn. It is an ex-post
shape diagnostic, not an operational forecast.
"""

import csv
import json
from collections import defaultdict
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np


HERE = Path(__file__).resolve().parent
DATA = HERE / "data"
SOURCE = DATA / "calendar_reconstruction_2025.csv"
EXAMPLES = ("2025-01-14", "2025-04-15", "2025-07-01", "2025-10-14")


def main():
    with SOURCE.open(newline="") as handle:
        raw = list(csv.DictReader(handle))
    days = defaultdict(list)
    for row in raw:
        days[row["settlement_date"]].append(row)

    daily = []
    original_errors = []
    scaled_errors = []
    ramps = []
    figure, axes = plt.subplots(2, 2, figsize=(10, 7), layout="constrained")
    for date, entries in sorted(days.items()):
        entries.sort(key=lambda r: int(r["settlement_period"]))
        observed = np.array([float(r["estimated_outturn_mw"]) for r in entries])
        calendar = np.array([float(r["calendar_model_mw"]) for r in entries])
        capacity = np.array([float(r["capacity_mw"]) for r in entries])
        multiplier = float(np.dot(observed, calendar) / np.dot(calendar, calendar))
        scaled = np.clip(multiplier * calendar, 0, capacity)
        active = (observed > 100) | (calendar > 100) | (scaled > 100)
        original_errors.extend(np.abs(calendar[active] - observed[active]))
        scaled_errors.extend(np.abs(scaled[active] - observed[active]))
        transitions = (observed[:-1] > 100) | (observed[1:] > 100)
        ramps.extend(np.abs(np.diff(observed))[transitions])
        daily.append({
            "date": date,
            "ex_post_multiplier": round(multiplier, 5),
            "calendar_mae_mw": round(float(np.mean(np.abs(calendar[active] - observed[active]))), 2),
            "scaled_mae_mw": round(float(np.mean(np.abs(scaled[active] - observed[active]))), 2),
        })
        if date in EXAMPLES:
            ax = axes.flat[EXAMPLES.index(date)]
            x = np.array([int(r["settlement_period"]) for r in entries])
            ax.plot(x, observed / 1000, label="Estimated outturn",
                    color="#d97320", lw=2)
            ax.plot(x, calendar / 1000, label="Calendar baseline",
                    color="#4b5563", ls="--", lw=1.5)
            ax.plot(x, scaled / 1000, label="Ex-post daily scale",
                    color="#2563a6", lw=1.6)
            ax.set(title=f"{date}  (scale={multiplier:.2f})",
                   xlabel="Settlement period", ylabel="Solar power (GW)",
                   xlim=(1, 48), ylim=(0, 15))
            ax.grid(alpha=0.25)
    axes.flat[0].legend(loc="upper left")
    figure.suptitle("Smooth daily shape; changing day-to-day amplitude")
    figure.savefig(DATA / "solar_shape_diagnostic_2025.png", dpi=180)
    plt.close(figure)

    with (DATA / "daily_amplitude_fits_2025.csv").open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(daily[0]))
        writer.writeheader()
        writer.writerows(daily)
    report = {
        "meaning": "Ex-post same-day shape diagnostic; not a day-ahead forecast",
        "days": len(daily),
        "calendar_active_mae_gw": round(float(np.mean(original_errors) / 1000), 3),
        "ex_post_scaled_active_mae_gw": round(float(np.mean(scaled_errors) / 1000), 3),
        "mae_reduction_fraction": round(
            1 - float(np.mean(scaled_errors) / np.mean(original_errors)), 3
        ),
        "actual_active_half_hour_ramp_median_gw": round(
            float(np.median(ramps) / 1000), 3
        ),
        "actual_active_half_hour_ramp_p95_gw": round(
            float(np.quantile(ramps, 0.95) / 1000), 3
        ),
    }
    (DATA / "solar_shape_diagnostic_2025.json").write_text(
        json.dumps(report, indent=2) + "\n"
    )
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
