"""Save dated Elexon technical declarations for three verified GB stations.

Snapshot: 2025-01-14 09:30 UTC. DUKES station capacity is a separate May
inventory; the simulation uses Elexon's *dated* MEL for its output limit.
"""

import csv
import json
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import urlopen

HERE = Path(__file__).resolve().parent
DATA = HERE / "data"
BASE = "https://data.elexon.co.uk/bmrs/api/v1/"
SNAPSHOT = "2025-01-14T09:30Z"
UNITS = {
    "T_CARR-1": ("CCGT", "Carrington Power"),
    "T_CARR-2": ("CCGT", "Carrington Power"),
    "E_BURGH-1": ("OCGT", "Burghfield"),
    "E_CHICK-1": ("OCGT", "Chickerell"),
}


def query(endpoint, **params):
    url = BASE + endpoint + "?" + urlencode(params)
    with urlopen(url, timeout=30) as handle:
        return url, json.load(handle)


def main():
    stations = list(csv.DictReader((DATA / "dukes_gb_thermal_stations_2023_2026.csv").open()))
    station_by_name = {r["station_name"]: r for r in stations if r["inventory_year"] == "2025"}
    reference = json.loads((HERE.parents[1] / "data/gb/raw/reference/elexon_bm_units_snapshot.json").read_text())
    bm_by_id = {r["elexonBmUnit"]: r for r in reference if r.get("elexonBmUnit")}
    rows, raw = [], {}
    for unit, (klass, station_name) in UNITS.items():
        urls, payload = {}, {}
        for key, endpoint, params in (
            ("rates", "balancing/dynamic/rates", {"bmUnit": unit, "snapshotAt": SNAPSHOT}),
            ("dynamic", "balancing/dynamic", {"bmUnit": unit, "snapshotAt": SNAPSHOT}),
            ("mel", "datasets/MELS", {"bmUnit": unit,
                    "from": "2025-01-14T09:00Z", "to": SNAPSHOT}),
        ):
            urls[key], payload[key] = query(endpoint, **params)
        dynamic = {r["dataset"]: r for r in payload["dynamic"]["data"]}
        rates = {r["dataset"]: r for r in payload["rates"]["data"]}
        mel = next((r for r in payload["mel"]["data"]
                    if r["timeFrom"] == "2025-01-14T09:30:00Z"), None)
        if mel is None or any(k not in dynamic for k in ("SEL", "MZT", "MNZT", "NDZ")) \
                or any(k not in rates for k in ("RURE", "RDRE")):
            raise RuntimeError(f"Incomplete dated technical data for {unit}")
        station = station_by_name[station_name]
        bm = bm_by_id[unit]

        def conservative_rate(dataset):
            # The full 3-segment declaration is retained in JSON; the simple
            # 1-minute simulator uses the slowest positive declared segment.
            values = [rates[dataset].get(f"rate{i}") for i in (1, 2, 3)]
            return min(x for x in values if x is not None and x > 0)

        rows.append({
            "bm_unit": unit, "model_class": klass, "station_name": station_name,
            "dukes_2025_station_installed_mw": station["installed_capacity_mw"],
            "bm_reference_2026_generation_capacity_mw": bm["generationCapacity"],
            "mel_2025_01_14_0930_mw": mel["levelFrom"],
            "sel_mw": dynamic["SEL"]["value"],
            "rure_conservative_mw_per_min": conservative_rate("RURE"),
            "rdre_conservative_mw_per_min": conservative_rate("RDRE"),
            "minimum_zero_min": dynamic["MZT"]["value"],
            "minimum_nonzero_min": dynamic["MNZT"]["value"],
            "notice_from_zero_min": dynamic["NDZ"]["value"],
            "rure_declared_at": rates["RURE"]["time"],
            "rdre_declared_at": rates["RDRE"]["time"],
            "sel_declared_at": dynamic["SEL"]["time"],
            "mel_notification_time": mel["notificationTime"],
        })
        raw[unit] = {"source_urls": urls, "payload": payload}
    (DATA / "elexon_unit_parameters_2025_01_14.json").write_text(json.dumps(raw, indent=2) + "\n")
    with (DATA / "elexon_unit_parameters_2025_01_14.csv").open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    for row in rows:
        print(row["bm_unit"], "MEL", row["mel_2025_01_14_0930_mw"],
              "SEL", row["sel_mw"], "up", row["rure_conservative_mw_per_min"],
              "down", row["rdre_conservative_mw_per_min"])


if __name__ == "__main__":
    main()
