"""Fetch four prior-noon NESO solar forecasts and pair them with outturns."""

import csv
import datetime as dt
import json
import urllib.parse
import urllib.request
from pathlib import Path


HERE = Path(__file__).resolve().parent
OUTTURN = HERE / "data" / "neso_embedded_solar_2023_2025.csv"
OUTPUT = HERE / "data" / "neso_solar_day_ahead_examples_2025.csv"
RESOURCE_ID = "fc13df13-2dad-4a1c-b9e3-4569efba4955"
DATES = ("2025-01-14", "2025-04-15", "2025-07-01", "2025-10-14")


def query_forecast(day: str) -> list[dict]:
    previous = (dt.date.fromisoformat(day) - dt.timedelta(days=1)).isoformat()
    sql = (
        'SELECT "SETTLEMENT_DATE","SETTLEMENT_PERIOD",'
        '"EMBEDDED_SOLAR_FORECAST","EMBEDDED_SOLAR_CAPACITY",'
        f'"Forecast_Datetime" FROM "{RESOURCE_ID}" '
        f'WHERE "SETTLEMENT_DATE" = \'{day}T00:00:00\' '
        f'AND "Forecast_Datetime" >= \'{previous}T12:00:00\' '
        f'AND "Forecast_Datetime" < \'{previous}T13:00:00\' LIMIT 100'
    )
    url = "https://api.neso.energy/api/3/action/datastore_search_sql?" + (
        urllib.parse.urlencode({"sql": sql})
    )
    with urllib.request.urlopen(url, timeout=40) as response:
        payload = json.load(response)
    if not payload.get("success"):
        raise RuntimeError(f"NESO query failed for {day}: {payload.get('error')}")
    records = payload["result"]["records"]
    times = {r["Forecast_Datetime"] for r in records}
    if len(records) not in (46, 48, 50) or len(times) != 1:
        raise ValueError(f"Unexpected forecast snapshot for {day}: {len(records)}, {times}")
    return records


def main() -> None:
    with OUTTURN.open(newline="") as handle:
        observed = {
            (r["settlement_date"], int(r["settlement_period"])): r
            for r in csv.DictReader(handle)
            if r["settlement_date"] in DATES
        }
    rows = []
    for day in DATES:
        forecast = query_forecast(day)
        for entry in forecast:
            period = int(entry["SETTLEMENT_PERIOD"])
            actual = observed[(day, period)]
            predicted = float(entry["EMBEDDED_SOLAR_FORECAST"])
            outturn = float(actual["embedded_solar_mw"])
            rows.append(
                {
                    "settlement_date": day,
                    "settlement_period": period,
                    "forecast_published_gmt": entry["Forecast_Datetime"],
                    "forecast_mw": predicted,
                    "estimated_outturn_mw": outturn,
                    "outturn_minus_forecast_mw": outturn - predicted,
                    "outturn_capacity_mw": actual["embedded_capacity_mw"],
                }
            )
    rows.sort(key=lambda r: (r["settlement_date"], r["settlement_period"]))
    with OUTPUT.open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    print(f"Wrote {len(rows)} paired forecast/outturn periods to {OUTPUT}")
    for day in DATES:
        daylight = [
            r for r in rows if r["settlement_date"] == day
            and (r["forecast_mw"] > 0 or r["estimated_outturn_mw"] > 0)
        ]
        mae = sum(abs(r["outturn_minus_forecast_mw"]) for r in daylight) / len(daylight)
        bias = sum(r["outturn_minus_forecast_mw"] for r in daylight) / len(daylight)
        print(f"{day}: {len(daylight)} active periods, MAE={mae:.0f} MW, bias={bias:.0f} MW")


if __name__ == "__main__":
    main()
