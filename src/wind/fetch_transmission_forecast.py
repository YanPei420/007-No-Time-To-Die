"""Cache NESO's 2025 transmission-connected day-ahead wind forecast."""

import csv
import json
import sys
import urllib.parse
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from component_data import ROOT

RESOURCE = "7524ec65-f782-4258-aaf8-5b926c17b966"
OUT = ROOT / "data/gb/raw/neso/day-ahead-wind-forecast/historic_day_ahead_wind_2025.csv"
FIELDS = ("Date", "Settlement_period", "Capacity", "Incentive_forecast", "Forecast_Timestamp")


def main():
    records = []
    for offset in (0, 10000):
        sql = (f'SELECT "Date", "Settlement_period", "Capacity", '
               f'"Incentive_forecast", "Forecast_Timestamp" FROM "{RESOURCE}" '
               "WHERE \"Date\" >= '2025-01-01' AND \"Date\" < '2026-01-01' "
               f'ORDER BY "Date", "Settlement_period" LIMIT 10000 OFFSET {offset}')
        url = "https://api.neso.energy/api/3/action/datastore_search_sql?" + urllib.parse.urlencode({"sql":sql})
        with urllib.request.urlopen(url, timeout=90) as response:
            result = json.load(response)
        if not result["success"]:
            raise RuntimeError(result.get("error"))
        records.extend(result["result"]["records"])
    if not 17500 <= len(records) <= 17550:
        raise ValueError(f"Unexpected forecast row count: {len(records)}")
    keys = [(r["Date"],int(r["Settlement_period"])) for r in records]
    if len(keys) != len(set(keys)):
        raise ValueError("Duplicate forecast settlement period")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    with OUT.open("w",newline="") as handle:
        writer=csv.DictWriter(handle,fieldnames=FIELDS)
        writer.writeheader();writer.writerows(records)
    print(f"Saved {len(records)} 2025 rows to {OUT}")


if __name__=="__main__":
    main()
