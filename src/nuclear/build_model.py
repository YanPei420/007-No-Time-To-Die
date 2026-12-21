"""Observed aggregate nuclear output and a slow daily-availability model."""

from __future__ import annotations

import json
import random
import sys
from collections import defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from component_data import fuelhh_days, quantile, write_rows

HERE = Path(__file__).resolve().parent
OUT = HERE / "data"


def sample_nuclear_day(month: int, bank, rng: random.Random,
                       trip_mw: float = 0.0, trip_period: int | None = None):
    """Daily aggregate baseline; a specified trip is a scenario assumption."""
    baseline = rng.choice(bank[month])
    if trip_mw < 0 or (trip_mw and not 1 <= trip_period <= 48):
        raise ValueError("Trip MW must be nonnegative and period 1–48")
    return [max(0.0, baseline - (trip_mw if trip_mw and i >= trip_period else 0.0))
            for i in range(1,49)]


def main():
    days = fuelhh_days("NUCLEAR")
    if len(days) < 1000:
        raise ValueError(f"Only {len(days)} complete nuclear days")
    features=[]
    training=defaultdict(list)
    final=defaultdict(list)
    for day, path in days.items():
        month=int(day[5:7]); level=quantile(path,.5)
        deviations=[abs(p-level) for p in path]
        ramp=max(abs(b-a) for a,b in zip(path,path[1:]))
        features.append({"date":day,"month":month,
                         "median_output_mw":round(level,1),
                         "energy_gwh":round(sum(path)/2000,3),
                         "within_day_p95_abs_from_median_mw":round(quantile(deviations,.95),1),
                         "max_30min_ramp_mw":round(ramp,1)})
        final[month].append((day,level))
        if day[:4] in {"2023","2024"}:
            training[month].append(level)
    write_rows(OUT/"daily_nuclear_features_2023_2025.csv",features)
    write_rows(OUT/"nuclear_daily_level_bank_2023_2025.csv",
               [{"date":day,"month":month,"median_output_mw":round(level,1)}
                for month, entries in sorted(final.items()) for day,level in entries])
    rng=random.Random(17)
    check=[]
    for row in features:
        if not row["date"].startswith("2025"):
            continue
        month=row["month"]
        samples=[sample_nuclear_day(month,training,rng)[0] for _ in range(100)]
        check.append({"date":row["date"],"observed_median_mw":row["median_output_mw"],
                      "scenario_mean_mw":round(sum(samples)/len(samples),1)})
    write_rows(OUT/"nuclear_distribution_check_2025.csv",check)
    train_levels=[v for entries in training.values() for v in entries]
    test_levels=[r["observed_median_mw"] for r in check]
    within=[r["within_day_p95_abs_from_median_mw"] for r in features]
    ramps=[r["max_30min_ramp_mw"] for r in features]
    report={"model":"month-conditioned empirical daily aggregate level, held constant within an ordinary day",
            "training_complete_days":len(train_levels),"held_out_2025_days":len(check),
            "train_level_median_mw":round(quantile(train_levels,.5),1),
            "test_2025_level_median_mw":round(quantile(test_levels,.5),1),
            "within_day_p95_deviation_median_mw":round(quantile(within,.5),1),
            "daily_max_ramp_p95_mw":round(quantile(ramps,.95),1),
            "test_level_mean_difference_mw":round(sum(r["scenario_mean_mw"]-r["observed_median_mw"] for r in check)/len(check),1),
            "trip_probability":"not identified from aggregate output; provide externally"}
    (OUT/"summary.json").write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(report,indent=2))


if __name__=="__main__":
    main()
