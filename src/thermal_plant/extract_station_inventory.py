"""Extract GB CCGT and single-cycle station capacities from DESNZ DUKES 5.11.

The 2026 government workbook includes historical 2023-25 worksheets.
Uses only the Python standard library to keep the extraction reproducible.
"""

import csv
import json
import re
import xml.etree.ElementTree as ET
from collections import defaultdict
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "data/gb/raw/reference/dukes_5_11_2026.xlsx"
OUT = Path(__file__).resolve().parent / "data"
NS = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
SHEETS = {2023: 9, 2024: 8, 2025: 7, 2026: 5}


def read_rows(archive: ZipFile, sheet_number: int, strings: list[str]):
    root = ET.fromstring(archive.read(f"xl/worksheets/sheet{sheet_number}.xml"))
    for row in root.findall(f".//{NS}sheetData/{NS}row"):
        values = {}
        for cell in row.findall(f"{NS}c"):
            match = re.match(r"[A-Z]+", cell.get("r", ""))
            value = cell.find(f"{NS}v")
            if not match or value is None:
                continue
            values[match.group()] = (strings[int(value.text)]
                                     if cell.get("t") == "s" else value.text)
        yield values


def main():
    OUT.mkdir(exist_ok=True)
    with ZipFile(SOURCE) as archive:
        root = ET.fromstring(archive.read("xl/sharedStrings.xml"))
        strings = ["".join(x.text or "" for x in item.iter(f"{NS}t")) for item in root]
        stations = []
        for year, sheet in SHEETS.items():
            rows = list(read_rows(archive, sheet, strings))
            if rows[5].get("H") != "InstalledCapacity (MW)":
                raise ValueError(f"Unexpected DUKES schema for {year}")
            for row in rows[6:]:
                if row.get("C") != "Fossil Fuel" or row.get("J") == "Northern Ireland":
                    continue  # Elexon FUELHH covers Great Britain, not all UK.
                if row.get("D") not in ("CCGT", "Single cycle"):
                    continue
                try:
                    capacity = float(row["H"])
                except (KeyError, ValueError):
                    continue
                if capacity <= 0:
                    continue
                stations.append({
                    "inventory_year": year,
                    "station_id": row.get("Q", "").strip(),
                    "station_name": row.get("B", "").strip(),
                    "company": row.get("A", "").strip(),
                    "model_class": "CCGT" if row["D"] == "CCGT" else "SINGLE_CYCLE",
                    "dukes_technology": row["D"],
                    "primary_fuel": row.get("F", "").strip(),
                    "installed_capacity_mw": capacity,
                    "country": row.get("J", "").strip(),
                    "region": row.get("K", "").strip(),
                    "grid_connection_type": row.get("I", "").strip(),
                })
    path = OUT / "dukes_gb_thermal_stations_2023_2026.csv"
    with path.open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(stations[0]))
        writer.writeheader()
        writer.writerows(stations)
    summary = defaultdict(lambda: {"stations": 0, "installed_capacity_mw": 0})
    for row in stations:
        bucket = summary[f"{row['inventory_year']}_{row['model_class']}"]
        bucket["stations"] += 1
        bucket["installed_capacity_mw"] += row["installed_capacity_mw"]
    (OUT / "dukes_thermal_inventory_summary.json").write_text(
        json.dumps(dict(summary), indent=2) + "\n")
    print(json.dumps(dict(summary), indent=2))


if __name__ == "__main__":
    main()
