"""Extract GB nuclear station installed MW from DESNZ DUKES table 5.11."""

import csv
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from component_data import ROOT, write_rows

SOURCE=ROOT/"data/gb/raw/reference/dukes_5_11_2026.xlsx"
OUT=Path(__file__).resolve().parent/"data/nuclear_stations_2023_2025.csv"
NS="{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
SHEETS={2023:9,2024:8,2025:7}


def main():
    results=[]
    with ZipFile(SOURCE) as archive:
        root=ET.fromstring(archive.read("xl/sharedStrings.xml"))
        strings=["".join(x.text or "" for x in item.iter(f"{NS}t")) for item in root]
        for year,sheet in SHEETS.items():
            root=ET.fromstring(archive.read(f"xl/worksheets/sheet{sheet}.xml"))
            for row in root.findall(f".//{NS}sheetData/{NS}row"):
                values={}
                for cell in row.findall(f"{NS}c"):
                    match=re.match(r"[A-Z]+",cell.get("r",""))
                    value=cell.find(f"{NS}v")
                    if match is None or value is None:continue
                    values[match.group()]=(strings[int(value.text)] if cell.get("t")=="s" else value.text)
                if values.get("C")!="Nuclear" or values.get("J")=="Northern Ireland":continue
                results.append({"inventory_year":year,"station_name":values.get("B",""),
                                "reactor_technology":values.get("D",""),
                                "installed_capacity_mw":float(values["H"]),
                                "country":values.get("J",""),
                                "station_id":values.get("Q","")})
    if len(results)!=15:raise ValueError(f"Expected five GB nuclear stations per year, got {len(results)}")
    write_rows(OUT,results)
    for year in SHEETS:
        selected=[r for r in results if r["inventory_year"]==year]
        print(year,len(selected),sum(r["installed_capacity_mw"] for r in selected))


if __name__=="__main__":main()
