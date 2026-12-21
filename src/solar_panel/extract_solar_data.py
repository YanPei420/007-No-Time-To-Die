"""Extract NESO embedded PV outturn and installed capacity from local raw CSVs."""

import csv
import json
import datetime as dt
from collections import Counter, defaultdict
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
OUTPUT = HERE / "data" / "neso_embedded_solar_2023_2025.csv"
SUMMARY = HERE / "data" / "outturn_summary.json"


def normalise_date(value: str) -> str:
    for fmt in ("%Y-%m-%d", "%d-%b-%y", "%d-%b-%Y"):
        try:
            return dt.datetime.strptime(value, fmt).date().isoformat()
        except ValueError:
            pass
    raise ValueError(f"Unsupported settlement date: {value}")


def main() -> None:
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    rows = []
    seen = set()
    by_year = defaultdict(list)
    periods_per_day = Counter()

    for year in (2023, 2024, 2025):
        source = (
            ROOT / "data" / "gb" / "raw" / "neso" / "historic-demand-data"
            / f"demanddata_{year}.csv"
        )
        with source.open(newline="", encoding="utf-8-sig") as handle:
            for raw in csv.DictReader(handle):
                date = normalise_date(raw["SETTLEMENT_DATE"])
                period = int(raw["SETTLEMENT_PERIOD"])
                key = (date, period)
                if key in seen:
                    raise ValueError(f"Duplicate settlement period: {key}")
                seen.add(key)
                power = float(raw["EMBEDDED_SOLAR_GENERATION"])
                capacity = float(raw["EMBEDDED_SOLAR_CAPACITY"])
                if not (capacity > 0 and 0 <= power <= capacity):
                    raise ValueError(f"Invalid PV power/capacity: {key}")
                row = {
                    "settlement_date": date,
                    "settlement_period": period,
                    "embedded_solar_mw": round(power, 3),
                    "embedded_capacity_mw": round(capacity, 3),
                    "capacity_factor": round(power / capacity, 6),
                }
                rows.append(row)
                by_year[year].append(row)
                periods_per_day[date] += 1

    rows.sort(key=lambda r: (r["settlement_date"], r["settlement_period"]))
    with OUTPUT.open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)

    summary = {
        "description": "NESO estimated embedded GB solar PV outturn, not panel-level metering",
        "source": "https://www.neso.energy/data-portal/historic-demand-data",
        "time_key": "UK settlement date and period; 46/50 periods on clock-change days",
        "by_year": {},
    }
    for year, group in by_year.items():
        powers = [r["embedded_solar_mw"] for r in group]
        capacities = [r["embedded_capacity_mw"] for r in group]
        summary["by_year"][str(year)] = {
            "periods": len(group),
            "days": sum(date.startswith(str(year)) for date in periods_per_day),
            "energy_gwh": round(sum(powers) * 0.5 / 1000, 3),
            "max_output_mw": max(powers),
            "capacity_mw_min": min(capacities),
            "capacity_mw_max": max(capacities),
            "mean_capacity_factor": round(
                sum(r["capacity_factor"] for r in group) / len(group), 5
            ),
            "settlement_periods_per_day": dict(
                sorted(
                    Counter(
                        count
                        for date, count in periods_per_day.items()
                        if date.startswith(str(year))
                    ).items()
                )
            ),
        }
    SUMMARY.write_text(json.dumps(summary, indent=2) + "\n")
    print(f"Wrote {len(rows)} periods to {OUTPUT}")
    print(json.dumps(summary["by_year"], indent=2))


if __name__ == "__main__":
    main()
