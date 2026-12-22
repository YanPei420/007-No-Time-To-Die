"""Shared readers for the existing wind and nuclear preprocessing scripts."""

from __future__ import annotations

import csv
import gzip
import json
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def fuelhh_days(fuel: str) -> dict[str, list[float]]:
    """Read Elexon FUELHH MW on complete 48-period ordinary days."""
    archive = ROOT / "data/gb/raw/elexon/fuelhh"
    files = sorted(archive.glob("202[345]-??.json.gz"))
    if len(files) != 36:
        raise FileNotFoundError(f"Expected 36 FUELHH archives in {archive}; see docs/GB_Data_Setup.md")
    rows = defaultdict(dict)
    for path in files:
        with gzip.open(path, "rt", encoding="utf-8") as handle:
            for row in json.load(handle):
                if row["fuelType"] == fuel:
                    day, period = row["settlementDate"], int(row["settlementPeriod"])
                    if period in rows[day]:
                        raise ValueError(f"Duplicate {fuel} record for {day}, period {period}")
                    rows[day][period] = float(row["generation"])
    ordinary = set(range(1, 49))
    return {
        day: [periods[p] for p in range(1, 49)]
        for day, periods in sorted(rows.items())
        if periods.keys() == ordinary
    }


def write_rows(path: Path, rows: list[dict]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)


def quantile(values, fraction: float) -> float:
    ordered = sorted(values)
    index = (len(ordered) - 1) * fraction
    lower = int(index)
    upper = min(lower + 1, len(ordered) - 1)
    return ordered[lower] + (index - lower) * (ordered[upper] - ordered[lower])
