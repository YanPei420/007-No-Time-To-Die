"""National Demand day-ahead forecast and empirical whole-day error model."""

from __future__ import annotations

import csv
import json
import random
from collections import defaultdict
from datetime import date
from pathlib import Path
from statistics import quantiles

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
OUT = HERE / "data"


def write_rows(path, rows):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)


def load_days():
    rows = defaultdict(dict)
    with (ROOT / "data/1b-incentive.csv").open(newline="", encoding="utf-8-sig") as handle:
        for row in csv.DictReader(handle):
            day = row["Date"][:10]
            if day[:4] not in {"2023", "2024", "2025"}:
                continue
            period = int(row["Settlement_Period"])
            if period in rows[day]:
                raise ValueError(f"Duplicate demand period {day}, {period}")
            try:
                rows[day][period] = (float(row["Demand_Forecast"]),
                                     float(row["Demand_Outturn"]))
            except ValueError:
                continue
    return {day: [periods[p] for p in range(1, 49)]
            for day, periods in sorted(rows.items())
            if len(periods) == 48 and set(periods) == set(range(1, 49))}


def bucket(day: str):
    d = date.fromisoformat(day)
    return d.month, int(d.weekday() >= 5)


def sample_demand_day(forecast_mw, month: int, weekend: bool,
                      bank, rng: random.Random):
    """One 48-period ND path. The caller supplies the day-ahead forecast."""
    if len(forecast_mw) != 48:
        raise ValueError("Expected 48 ordinary settlement periods")
    pool = bank[(month, int(weekend))]
    error = rng.choice(pool)
    return [max(0.0, f + e) for f, e in zip(forecast_mw, error)]


def main():
    days = load_days()
    if len(days) < 1000:
        raise ValueError(f"Only {len(days)} complete demand days")
    features = []
    for day, values in days.items():
        forecast = [x[0] for x in values]
        outturn = [x[1] for x in values]
        error = [a - f for f, a in values]
        features.append({"date": day, "month": bucket(day)[0],
                         "weekend": bucket(day)[1],
                         "forecast_energy_gwh": round(sum(forecast) / 2000, 3),
                         "outturn_energy_gwh": round(sum(outturn) / 2000, 3),
                         "outturn_peak_mw": round(max(outturn), 1),
                         "outturn_peak_period": outturn.index(max(outturn)) + 1,
                         "outturn_max_30min_ramp_mw": round(max(abs(b-a) for a,b in zip(outturn,outturn[1:])),1),
                         "error_daily_mean_mw": round(sum(error)/48,1),
                         "error_max_abs_mw": round(max(map(abs,error)),1)})
    write_rows(OUT / "daily_demand_features_2023_2025.csv", features)

    training = defaultdict(list)
    final = defaultdict(list)
    for day, values in days.items():
        error = [a - f for f, a in values]
        final[bucket(day)].append((day,error))
        if day[:4] in {"2023", "2024"}:
            training[bucket(day)].append(error)
    bank_rows = [{"date": day, "month": key[0], "weekend": key[1],
                  "settlement_period": i+1, "error_mw": round(value,1)}
                 for key, entries in sorted(final.items()) for day, path in entries
                 for i, value in enumerate(path)]
    write_rows(OUT / "demand_error_day_bank_2023_2025.csv", bank_rows)

    rng = random.Random(17)
    check = []
    for day, values in days.items():
        if not day.startswith("2025"):
            continue
        forecast = [f for f, _ in values]
        actual = [a for _, a in values]
        samples = [sample_demand_day(forecast,*bucket(day),training,rng)
                   for _ in range(100)]
        check.append({"date":day,"observed_peak_mw":round(max(actual),1),
                      "scenario_mean_peak_mw":round(sum(max(s) for s in samples)/len(samples),1),
                      "observed_energy_gwh":round(sum(actual)/2000,3),
                      "scenario_mean_energy_gwh":round(sum(sum(s) for s in samples)/len(samples)/2000,3)})
    write_rows(OUT / "demand_distribution_check_2025.csv",check)
    test_errors = [a-f for day, values in days.items() if day.startswith("2025")
                   for f,a in values]
    train_errors = [e for paths in training.values() for path in paths for e in path]
    report = {"model":"published day-ahead ND forecast + a sampled 48-period historical error path",
              "training_complete_days":sum(map(len,training.values())),
              "held_out_2025_days":len(check),
              "train_error_mae_mw":round(sum(map(abs,train_errors))/len(train_errors),1),
              "test_2025_error_mae_mw":round(sum(map(abs,test_errors))/len(test_errors),1),
              "train_error_p95_abs_mw":round(quantiles(list(map(abs,train_errors)), n=20, method="inclusive")[-1],1),
              "test_2025_error_p95_abs_mw":round(quantiles(list(map(abs,test_errors)), n=20, method="inclusive")[-1],1),
              "test_peak_mean_difference_mw":round(sum(r["scenario_mean_peak_mw"]-r["observed_peak_mw"] for r in check)/len(check),1),
              "test_energy_mean_difference_gwh":round(sum(r["scenario_mean_energy_gwh"]-r["observed_energy_gwh"] for r in check)/len(check),2)}
    (OUT / "summary.json").write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(report,indent=2))


if __name__ == "__main__":
    main()
