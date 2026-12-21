"""Create an auditable GB gas-BMU technical snapshot for 14 Jan 2025 09:30 UTC.

Fuel labels come from a later Elexon reference snapshot, so coverage is an
audit rather than a complete, historically registered fleet census.
"""

import csv
import gzip
import json
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import urlopen

ROOT = Path(__file__).resolve().parents[2]
OUT = Path(__file__).resolve().parent / "data"
RAW = ROOT / "data/gb/raw/elexon/thermal_params_2025_01_14"
BASE = "https://data.elexon.co.uk/bmrs/api/v1/"
AT = "2025-01-14T09:30:00Z"


def get_cached(name, endpoint, params):
    RAW.mkdir(parents=True, exist_ok=True)
    target = RAW / f"{name}.json.gz"
    url = BASE + endpoint + "?" + urlencode(params)
    if target.exists():
        with gzip.open(target, "rt") as handle:
            return url, json.load(handle)
    with urlopen(url, timeout=40) as handle:
        payload = json.load(handle)
    with gzip.open(target, "wt") as handle:
        json.dump(payload, handle)
    return url, payload


def latest_by_unit_dataset(records):
    selected = {}
    for item in records:
        unit = item.get("bmUnit")
        stamp = item.get("time", "")
        if not unit or stamp > AT:
            continue
        key = unit, item["dataset"]
        if key not in selected or stamp > selected[key]["time"]:
            selected[key] = item
    return selected


def main():
    OUT.mkdir(exist_ok=True)
    queries = {
        "rates": ("balancing/dynamic/rates/all",
                  {"settlementDate": "2025-01-14", "settlementPeriod": 20}),
        "dynamic": ("balancing/dynamic/all",
                    {"settlementDate": "2025-01-14", "settlementPeriod": 20}),
        "mel": ("datasets/MELS",
                {"from": "2025-01-14T09:00Z", "to": "2025-01-14T09:30Z"}),
    }
    payload, urls = {}, {}
    for name, (endpoint, params) in queries.items():
        urls[name], payload[name] = get_cached(name, endpoint, params)
    rates = latest_by_unit_dataset(payload["rates"]["data"])
    dynamic = latest_by_unit_dataset(payload["dynamic"]["data"])
    mels = {}
    for item in payload["mel"]["data"]:
        if not (item.get("bmUnit") and item["timeFrom"] <= AT < item["timeTo"]
                and item["notificationTime"] <= AT):
            continue
        unit = item["bmUnit"]
        if unit not in mels or item["notificationSequence"] > mels[unit]["notificationSequence"]:
            mels[unit] = item
    reference = json.loads((ROOT / "data/gb/raw/reference/elexon_bm_units_snapshot.json").read_text())
    units = [u for u in reference if u.get("fuelType") in ("CCGT", "OCGT")
             and u.get("elexonBmUnit") and float(u.get("generationCapacity") or 0) > 0]
    rows = []
    for u in units:
        bm = u["elexonBmUnit"]
        rate_up, rate_down = rates.get((bm, "RURE"), {}), rates.get((bm, "RDRE"), {})
        dyn = {name: dynamic.get((bm, name), {}) for name in ("SEL", "MZT", "MNZT", "NDZ")}
        mel = mels.get(bm, {})
        row = {
            "bm_unit": bm, "fuel_type_reference_2026": u["fuelType"],
            "bm_unit_name": u.get("bmUnitName") or "",
            "reference_2026_generation_capacity_mw": u["generationCapacity"],
            "mel_mw_at_2025_01_14_0930": mel.get("levelFrom", ""),
            "sel_mw": dyn["SEL"].get("value", ""),
            "mzt_min": dyn["MZT"].get("value", ""),
            "mnzt_min": dyn["MNZT"].get("value", ""),
            "ndz_min": dyn["NDZ"].get("value", ""),
            "rure_rate1_mw_per_min": rate_up.get("rate1", ""),
            "rure_elbow2_mw": rate_up.get("elbow2", ""),
            "rure_rate2_mw_per_min": rate_up.get("rate2", ""),
            "rure_elbow3_mw": rate_up.get("elbow3", ""),
            "rure_rate3_mw_per_min": rate_up.get("rate3", ""),
            "rdre_rate1_mw_per_min": rate_down.get("rate1", ""),
            "rdre_elbow2_mw": rate_down.get("elbow2", ""),
            "rdre_rate2_mw_per_min": rate_down.get("rate2", ""),
            "rdre_elbow3_mw": rate_down.get("elbow3", ""),
            "rdre_rate3_mw_per_min": rate_down.get("rate3", ""),
            "mel_notification_time": mel.get("notificationTime", ""),
            "sel_declaration_time": dyn["SEL"].get("time", ""),
            "rure_declaration_time": rate_up.get("time", ""),
            "rdre_declaration_time": rate_down.get("time", ""),
        }
        rows.append(row)
    rows.sort(key=lambda r: (r["fuel_type_reference_2026"], r["bm_unit"]))
    with (OUT / "elexon_gas_bmu_snapshot_2025_01_14.csv").open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    coverage = {}
    for fuel in ("CCGT", "OCGT"):
        subset = [r for r in rows if r["fuel_type_reference_2026"] == fuel]
        coverage[fuel] = {
            "reference_units": len(subset),
            "mel_present": sum(r["mel_mw_at_2025_01_14_0930"] != "" for r in subset),
            "sel_present": sum(r["sel_mw"] != "" for r in subset),
            "rure_present": sum(r["rure_rate1_mw_per_min"] != "" for r in subset),
            "rdre_present": sum(r["rdre_rate1_mw_per_min"] != "" for r in subset),
            "all_core_present": sum(all(r[k] != "" for k in (
                "mel_mw_at_2025_01_14_0930", "sel_mw", "mzt_min", "mnzt_min",
                "ndz_min", "rure_rate1_mw_per_min", "rdre_rate1_mw_per_min"))
                for r in subset),
            "usable_with_positive_mel": sum(
                all(r[k] != "" for k in (
                    "mel_mw_at_2025_01_14_0930", "sel_mw", "mzt_min", "mnzt_min",
                    "ndz_min", "rure_rate1_mw_per_min", "rdre_rate1_mw_per_min"))
                and float(r["mel_mw_at_2025_01_14_0930"] or 0) > 0
                for r in subset),
        }
    summary = {
        "snapshot_at_utc": AT,
        "reference_fuel_labels_retrieved_at_utc": "2026-12-09T23:12:32Z",
        "source_urls": urls,
        "source_response_row_counts": {k: len(v["data"]) for k, v in payload.items()},
        "coverage": coverage,
        "caution": "2026 reference BMU fuel labels are used to select a 2025 technical snapshot; this is not a complete 2025 BMU census or a station-to-unit crosswalk.",
    }
    (OUT / "elexon_gas_bmu_snapshot_summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(json.dumps(coverage, indent=2))


if __name__ == "__main__":
    main()
