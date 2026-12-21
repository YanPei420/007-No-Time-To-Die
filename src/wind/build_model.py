"""Separate embedded and transmission wind; preserve paired day-ahead errors."""

from __future__ import annotations

import csv
import json
import random
import sys
from collections import defaultdict
from datetime import date, datetime, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from component_data import ROOT, fuelhh_days, quantile, write_rows

HERE=Path(__file__).resolve().parent
OUT=HERE/"data"


def embedded_days():
    rows=defaultdict(dict)
    for year in (2023,2024,2025):
        path=ROOT/f"data/gb/raw/neso/historic-demand-data/demanddata_{year}.csv"
        with path.open(newline="",encoding="utf-8-sig") as handle:
            for row in csv.DictReader(handle):
                raw_day=row["SETTLEMENT_DATE"]
                if raw_day[:4].isdigit():
                    day=raw_day[:10]
                else:
                    fmt="%d-%b-%Y" if len(raw_day)==11 else "%d-%b-%y"
                    day=datetime.strptime(raw_day,fmt).date().isoformat()
                p=int(row["SETTLEMENT_PERIOD"])
                if p in rows[day]:
                    raise ValueError(f"Duplicate embedded wind {day}, {p}")
                rows[day][p]=(float(row["EMBEDDED_WIND_GENERATION"]),
                              float(row["EMBEDDED_WIND_CAPACITY"]))
    return {day:[periods[p] for p in range(1,49)]
            for day,periods in sorted(rows.items())
            if len(periods)==48 and set(periods)==set(range(1,49))}


def forecast_days():
    path=ROOT/"data/gb/raw/neso/day-ahead-wind-forecast/historic_day_ahead_wind_2025.csv"
    rows=defaultdict(dict)
    with path.open(newline="") as handle:
        for row in csv.DictReader(handle):
            day=row["Date"][:10];p=int(row["Settlement_period"])
            if p in rows[day]:
                raise ValueError(f"Duplicate transmission forecast {day}, {p}")
            rows[day][p]=(float(row["Incentive_forecast"]),float(row["Capacity"]),
                          row["Forecast_Timestamp"])
    return {day:[periods[p] for p in range(1,49)]
            for day,periods in rows.items()
            if len(periods)==48 and set(periods)==set(range(1,49))}


def sample_wind_day(embedded_forecast, transmission_forecast,
                    embedded_capacity, transmission_capacity,
                    paired_error_bank, rng:random.Random):
    """Sample one *shared-date* 48-period wind error pair, then enforce limits."""
    if any(len(x)!=48 for x in (embedded_forecast,transmission_forecast,
                               embedded_capacity,transmission_capacity)):
        raise ValueError("Expected four 48-period paths")
    source_day,e_error,t_error=rng.choice(paired_error_bank)
    e=[min(max(0,f+err),cap) for f,err,cap in zip(embedded_forecast,e_error,embedded_capacity)]
    t=[min(max(0,f+err),cap) for f,err,cap in zip(transmission_forecast,t_error,transmission_capacity)]
    return source_day,e,t


def main():
    embedded=embedded_days();transmission=fuelhh_days("WIND")
    forecast=forecast_days()
    features=[]
    for day in sorted(embedded.keys() & transmission.keys()):
        e=embedded[day];t=transmission[day]
        e_power=[r[0] for r in e];t_power=t
        cap=[r[1] for r in e]
        features.append({"date":day,"month":int(day[5:7]),
                         "embedded_energy_gwh":round(sum(e_power)/2000,3),
                         "transmission_energy_gwh":round(sum(t_power)/2000,3),
                         "embedded_mean_capacity_factor":round(sum(a/c for a,c in e)/48,4),
                         "embedded_max_30min_ramp_mw":round(max(abs(b-a) for a,b in zip(e_power,e_power[1:])),1),
                         "transmission_max_30min_ramp_mw":round(max(abs(b-a) for a,b in zip(t_power,t_power[1:])),1)})
    write_rows(OUT/"daily_wind_features_2023_2025.csv",features)

    joint=defaultdict(dict)
    path=ROOT/"src/joint_forecast_errors/data/model_ready_errors_2025.csv"
    with path.open(newline="") as handle:
        for row in csv.DictReader(handle):
            joint[row["date"]][int(row["period"])]=row
    paired=[];bank=[]
    invalid_forecast_days=[]
    for day in sorted(joint.keys() & forecast.keys() & transmission.keys() & embedded.keys()):
        records=joint[day]
        if len(records)!=48:
            continue
        # The live NESO historical resource contains some rows overwritten
        # with a 2026 timestamp. Those are not valid 2025 day-ahead inputs.
        previous_day=(date.fromisoformat(day)-timedelta(days=1)).isoformat()
        if any(r[2][:10] != previous_day
               for r in forecast[day]):
            invalid_forecast_days.append(day)
            continue
        e_error=[];t_error=[]
        for p in range(1,49):
            row=records[p];wf,cap,issued=forecast[day][p-1]
            e_act=embedded[day][p-1][0];t_act=transmission[day][p-1]
            ef=float(row["embedded_wind_forecast_mw"])
            # The joint archive already checked the embedded outturn alignment.
            if abs(e_act-float(row["embedded_wind_estimated_outturn_mw"]))>1e-6:
                raise ValueError(f"Embedded wind outturn mismatch {day} {p}")
            ee=e_act-ef;te=t_act-wf
            e_error.append(ee);t_error.append(te)
            paired.append({"date":day,"period":p,
                           "embedded_forecast_mw":round(ef,1),
                           "embedded_outturn_mw":round(e_act,1),
                           "embedded_error_mw":round(ee,1),
                           "transmission_forecast_mw":round(wf,1),
                           "transmission_outturn_mw":round(t_act,1),
                           "transmission_error_mw":round(te,1),
                           "transmission_capacity_mw":round(cap,1),
                           "transmission_forecast_issued":issued})
        bank.append((day,e_error,t_error))
    if len(bank)<300:
        raise ValueError(f"Only {len(bank)} matched wind forecast days")
    write_rows(OUT/"paired_wind_forecast_errors_2025.csv",paired)

    train=[b for b in bank if b[0]<"2025-10-01"]
    test=[b for b in bank if b[0]>="2025-10-01"]
    rng=random.Random(17)
    check=[]
    for day,_,_ in test:
        f=forecast[day];j=joint[day]
        ef=[float(j[p]["embedded_wind_forecast_mw"]) for p in range(1,49)]
        tf=[r[0] for r in f]
        ec=[r[1] for r in embedded[day]]
        tc=[r[1] for r in f]
        draws=[sample_wind_day(ef,tf,ec,tc,train,rng) for _ in range(100)]
        observed_e=sum(r[0] for r in embedded[day])/2000
        observed_t=sum(transmission[day])/2000
        check.append({"date":day,"observed_embedded_gwh":round(observed_e,3),
                      "scenario_mean_embedded_gwh":round(sum(sum(x[1])/2000 for x in draws)/len(draws),3),
                      "observed_transmission_gwh":round(observed_t,3),
                      "scenario_mean_transmission_gwh":round(sum(sum(x[2])/2000 for x in draws)/len(draws),3)})
    write_rows(OUT/"wind_distribution_check_q4_2025.csv",check)
    def mae(items):return sum(map(abs,items))/len(items)
    def errors(group,index):return [e for b in group for e in b[index]]
    report={"model":"published forecasts + jointly sampled 48-period embedded and transmission error paths",
            "feature_days_2023_2025":len(features),"paired_2025_days":len(bank),
            "invalid_transmission_forecast_dates_excluded":invalid_forecast_days,
            "fit_days_jan_sep_2025":len(train),"held_out_days_oct_dec_2025":len(test),
            "embedded_error_mae_mw_train":round(mae(errors(train,1)),1),
            "embedded_error_mae_mw_test":round(mae(errors(test,1)),1),
            "transmission_error_mae_mw_train":round(mae(errors(train,2)),1),
            "transmission_error_mae_mw_test":round(mae(errors(test,2)),1),
            "transmission_error_p95_abs_mw_test":round(quantile(list(map(abs,errors(test,2))),.95),1),
            "test_embedded_mean_energy_difference_gwh":round(sum(r["scenario_mean_embedded_gwh"]-r["observed_embedded_gwh"] for r in check)/len(check),2),
            "test_transmission_mean_energy_difference_gwh":round(sum(r["scenario_mean_transmission_gwh"]-r["observed_transmission_gwh"] for r in check)/len(check),2)}
    (OUT/"summary.json").write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(report,indent=2))


if __name__=="__main__":main()
