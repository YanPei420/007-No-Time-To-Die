"""Extract GB aggregate gas-generation features from the local Elexon FUELHH archive.

Run from any directory: python src/thermal_plant/extract_thermal_data.py
Only complete, non-DST, quality-screened days enter the scenario bank.
"""

from __future__ import annotations

import csv
import gzip
import json
from collections import defaultdict
from datetime import date
from pathlib import Path
from statistics import mean, median

ROOT = Path(__file__).resolve().parents[2]
RAW = ROOT / "data/gb/raw/elexon/fuelhh"
OUT = Path(__file__).resolve().parent / "data"
FUELS = ("CCGT", "OCGT", "COAL")


def quantile(values: list[float], p: float) -> float:
    ordered = sorted(values)
    if not ordered:
        raise ValueError("empty sample")
    index = (len(ordered) - 1) * p
    low = int(index)
    high = min(low + 1, len(ordered) - 1)
    return ordered[low] + (index - low) * (ordered[high] - ordered[low])


def write_csv(path: Path, rows: list[dict], fields: list[str]) -> None:
    with path.open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields)
        writer.writeheader()
        writer.writerows(rows)


def main() -> None:
    OUT.mkdir(exist_ok=True)
    archive = sorted(RAW.glob("20??-??.json.gz"))
    if len(archive) != 36:
        raise RuntimeError(f"Expected 36 archived months, found {len(archive)}")
    records: dict[str, dict[int, dict[str, int]]] = defaultdict(lambda: defaultdict(dict))
    for path in archive:
        with gzip.open(path, "rt") as handle:
            for entry in json.load(handle):
                fuel = entry["fuelType"]
                if fuel not in FUELS:
                    continue
                day, period = entry["settlementDate"], int(entry["settlementPeriod"])
                if fuel in records[day][period]:
                    raise RuntimeError(f"Duplicate {day}, {period}, {fuel}")
                records[day][period][fuel] = int(entry["generation"])

    period_rows, day_rows, bank_rows = [], [], []
    quality = defaultdict(list)
    for day in sorted(records):
        periods = records[day]
        d = date.fromisoformat(day)
        expected = list(range(1, 49))
        if len(periods) != 48 or sorted(periods) != expected:
            quality["nonstandard_or_incomplete_day"].append(day)
            continue
        if any(set(periods[p]) != set(FUELS) for p in expected):
            quality["missing_fuel_record"].append(day)
            continue
        series = {fuel: [periods[p][fuel] for p in expected] for fuel in FUELS}
        if any(x < 0 for values in series.values() for x in values):
            quality["negative_generation"].append(day)
            continue
        ccgt, ocgt = series["CCGT"], series["OCGT"]
        ccgt_change = [ccgt[i] - ccgt[i - 1] for i in range(1, 48)]
        # Isolated 5+ GW moves include 0-MW dropouts in the raw archive.
        # Excluding the whole day avoids interpolating a potentially bad curve.
        if max(map(abs, ccgt_change)) > 5000:
            quality["ccgt_jump_above_5gw"].append(day)
            continue
        for p in expected:
            period_rows.append({
                "date": day, "period": p, "month": d.month,
                "weekend": int(d.weekday() >= 5),
                "ccgt_mw": ccgt[p - 1], "ocgt_mw": ocgt[p - 1],
                "coal_mw": series["COAL"][p - 1],
            })
        ocgt_change = [ocgt[i] - ocgt[i - 1] for i in range(1, 48)]
        day_rows.append({
            "date": day, "year": d.year, "month": d.month,
            "weekend": int(d.weekday() >= 5),
            "ccgt_energy_mwh": round(sum(ccgt) / 2, 1),
            "ccgt_min_mw": min(ccgt), "ccgt_max_mw": max(ccgt),
            "ccgt_up_max_mw_per_halfhour": max(ccgt_change),
            "ccgt_down_max_mw_per_halfhour": -min(ccgt_change),
            "ocgt_energy_mwh": round(sum(ocgt) / 2, 1),
            "ocgt_peak_mw": max(ocgt),
            "ocgt_active_periods": sum(x > 0 for x in ocgt),
            "coal_energy_mwh": round(sum(series["COAL"]) / 2, 1),
        })
        if d.year <= 2024:
            bank_rows.append({
                "year": d.year, "month": d.month, "day": d.day,
                "weekend": int(d.weekday() >= 5),
                **{f"ccgt_{p:02d}": ccgt[p - 1] for p in expected},
                **{f"ocgt_{p:02d}": ocgt[p - 1] for p in expected},
            })

    write_csv(OUT / "thermal_halfhour_2023_2025.csv", period_rows, list(period_rows[0]))
    write_csv(OUT / "thermal_daily_features_2023_2025.csv", day_rows, list(day_rows[0]))
    write_csv(OUT / "thermal_day_bank_train_2023_2024.csv", bank_rows, list(bank_rows[0]))

    train_days = [row for row in day_rows if row["year"] <= 2024]
    test_days = [row for row in day_rows if row["year"] == 2025]
    train_periods = [row for row in period_rows if row["date"][:4] in ("2023", "2024")]
    test_periods = [row for row in period_rows if row["date"][:4] == "2025"]

    def stats(days: list[dict], periods: list[dict]) -> dict:
        c = [r["ccgt_mw"] for r in periods]
        o = [r["ocgt_mw"] for r in periods]
        up, down, ocgt_up, ocgt_down = [], [], [], []
        for i in range(1, len(periods)):
            if periods[i]["date"] == periods[i - 1]["date"]:
                dc = periods[i]["ccgt_mw"] - periods[i - 1]["ccgt_mw"]
                if dc > 0:
                    up.append(dc)
                elif dc < 0:
                    down.append(-dc)
                do = periods[i]["ocgt_mw"] - periods[i - 1]["ocgt_mw"]
                if do > 0:
                    ocgt_up.append(do)
                elif do < 0:
                    ocgt_down.append(-do)
        return {
            "days": len(days), "periods": len(periods),
            "ccgt_energy_twh": round(sum(c) / 2e6, 3),
            "ccgt_mean_mw": round(mean(c), 1),
            "ccgt_max_observed_mw": max(c),
            "ccgt_daily_energy_mwh_median": round(median(r["ccgt_energy_mwh"] for r in days)),
            "ccgt_daily_energy_mwh_p10": round(quantile([r["ccgt_energy_mwh"] for r in days], .1)),
            "ccgt_daily_energy_mwh_p90": round(quantile([r["ccgt_energy_mwh"] for r in days], .9)),
            "ccgt_up_change_mw_per_halfhour_p95": round(quantile(up, .95)),
            "ccgt_up_change_mw_per_halfhour_p99": round(quantile(up, .99)),
            "ccgt_down_change_mw_per_halfhour_p95": round(quantile(down, .95)),
            "ccgt_down_change_mw_per_halfhour_p99": round(quantile(down, .99)),
            "ocgt_energy_gwh": round(sum(o) / 2000, 2),
            "ocgt_max_observed_mw": max(o),
            "ocgt_nonzero_fraction": round(sum(x > 0 for x in o) / len(o), 3),
            "ocgt_up_change_mw_per_halfhour_p99": round(quantile(ocgt_up, .99)),
            "ocgt_down_change_mw_per_halfhour_p99": round(quantile(ocgt_down, .99)),
        }

    monthly = []
    for year in (2023, 2024, 2025):
        for month in range(1, 13):
            subset = [r for r in day_rows if r["year"] == year and r["month"] == month]
            monthly.append({
                "year": year, "month": month, "days": len(subset),
                "ccgt_daily_energy_mwh_median": round(median(r["ccgt_energy_mwh"] for r in subset)),
                "ccgt_daily_energy_mwh_p10": round(quantile([r["ccgt_energy_mwh"] for r in subset], .1)),
                "ccgt_daily_energy_mwh_p90": round(quantile([r["ccgt_energy_mwh"] for r in subset], .9)),
                "ocgt_daily_energy_mwh_median": round(median(r["ocgt_energy_mwh"] for r in subset)),
            })
    write_csv(OUT / "thermal_monthly_features.csv", monthly, list(monthly[0]))
    summary = {
        "source": "Elexon FUELHH local monthly archives, average MW per settlement period",
        "quality_rule": "Keep 48-period days with all three fuels and nonnegative values; drop days with CCGT absolute adjacent change >5000 MW.",
        "excluded_dates": dict(quality),
        "train_2023_2024": stats(train_days, train_periods),
        "holdout_2025": stats(test_days, test_periods),
        "notes": [
            "CCGT and OCGT are national fuel aggregates, not individual plants.",
            "Observed half-hour changes are dispatch outcomes, not certified plant ramp limits.",
            "The empirical maximum is not installed or available capacity.",
        ],
    }
    (OUT / "thermal_summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(json.dumps({k: summary[k] for k in ("excluded_dates", "train_2023_2024", "holdout_2025")}, indent=2))


if __name__ == "__main__":
    main()
