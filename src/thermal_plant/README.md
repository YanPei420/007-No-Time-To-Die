# GB thermal generation: declared units and empirical dispatch

## Model distinction and current choice

Solar generation is weather-driven and modeled as an uncertain supply curve.
CCGT and OCGT generation is **dispatchable**: a system operator requests a
power trajectory, while available capacity, commitment and dynamic limits
determine what each unit can actually deliver. For the accident-probability
question, the [CCGT](ccgt/README.md) and [OCGT](ocgt/README.md) unit models
are the main controlled-supply components. The older aggregate day-curve
sampler below is retained to describe historical dispatch patterns; its
empirical maxima and assumed time constants are not plant specifications.

This component represents **Great Britain aggregate gas-fired generation**, not
one physical power station. The presentation's dispatchable thermal source is
modeled as CCGT (main gas supply) plus OCGT (small, more flexible gas supply).
Coal is retained only as a data check: GB's last coal station stopped generating
on 30 September 2024 [NESO](https://www.neso.energy/document/350046/download#page=26).
Elexon's 2025 FUELHH archive contains three tiny positive COAL entries (123 MWh
in total on the quality-screened days); these are not treated as an operating
coal fleet.

## Reproduce

Download the monthly Elexon FUELHH archives and DUKES 5.11 workbook as
listed in the [data setup guide](../../docs/GB_Data_Setup.md).

From the repository root:

```bash
python src/thermal_plant/extract_thermal_data.py
python src/thermal_plant/plot_thermal_features.py
python src/thermal_plant/extract_station_inventory.py
python src/thermal_plant/fetch_gas_bmu_snapshot.py
python src/thermal_plant/fetch_unit_parameters.py
matlab -batch "addpath('src/thermal_plant'); runThermalDemo"
matlab -batch "addpath('src/thermal_plant'); runDeclaredUnitDemo"
```

`extract_thermal_data.py` reads the 36 existing compressed monthly files in
`data/gb/raw/elexon/fuelhh/`; it makes no network requests. The original source
is Elexon's [FUELHH half-hourly generation outturn by fuel type](https://developer.data.elexon.co.uk/).
Each `generation` value is average MW over a settlement period. We convert to
energy with `MWh = MW × 0.5 h` on ordinary 48-period days.

| Output | Purpose |
| --- | --- |
| `data/thermal_halfhour_2023_2025.csv` | Screened CCGT, OCGT and COAL period-level MW |
| `data/thermal_daily_features_2023_2025.csv` | Daily energy, extrema, observed changes and OCGT activity |
| `data/thermal_monthly_features.csv` | Monthly daily-energy quantiles |
| `data/thermal_day_bank_train_2023_2024.csv` | Paired 48-period CCGT/OCGT curves for scenario sampling |
| `data/thermal_summary.json` | Counts, quantiles, quality exclusions and assumptions |
| `data/thermal_distribution_check_2025.json` | Descriptive held-out comparison |
| `data/ccgt_monthly_energy.png`, `data/ccgt_intraday_examples.png` | Actual-data feature plots |
| `data/thermal_demo.csv`, `data/thermal_demo.png` | Reproducible MATLAB response to a dispatch request |
| `data/dukes_gb_thermal_stations_2023_2026.csv` | DESNZ station-level installed capacities and fuel/technology labels |
| `data/elexon_unit_parameters_2025_01_14.csv`, `.json` | Dated technical declarations for four verified BMUs, with raw API responses |
| `data/elexon_gas_bmu_snapshot_2025_01_14.csv`, `...summary.json` | Wider BMU parameter audit, including missing-value coverage |
| `data/declared_unit_demo.csv`, `.png` | Separate CCGT/OCGT controlled-unit simulation |
| `data/ocgt_start_detail.png` | One-minute view of the OCGT notice and run-up response |

### Station capacity versus operational limits

The official [DUKES 5.11 workbook](https://assets.publishing.service.gov.uk/media/6a6a365b0ddb7e4831c629f3/DUKES_5.11.xlsx)
has a May 2025 historical sheet. Restricting it to Great Britain (excluding
Northern Ireland) gives 31 CCGT stations with **29,174 MW** installed and
30 "single cycle" stations with **2,530 MW** installed. This is the government
major-power-producer station list, not a census of every embedded generator.
"Single cycle" is a technology label and includes some diesel/gas-oil and
engine sites, so it should not be equated exactly with Elexon's OCGT outturn.

For the [dated BMU example](data/elexon_unit_parameters_2025_01_14.csv),
Carrington's two units had 443 and 438 MW MEL at 09:30 UTC on 14 January
2025; their DUKES May 2025 **site installed capacity** is 884 MW. Burghfield
and Chickerell each had 45 MW MEL, versus 50 MW installed at each site.
MEL is a time-dependent maximum export declaration; installed capacity is
not guaranteed available output. Elexon's [RURE/RDRE](https://bmrs.elexon.co.uk/api-documentation/endpoint)
and [SEL](https://www.elexon.co.uk/bsc/glossary/stable-export-limit/) supply
unit-level movement and minimum stable-output values. These declared limits
replace the old historical-maximum and assumed-lag choices in the new unit
demo. The four units are explicitly selected examples, not a GB-wide unit
parameter census.

`fetch_gas_bmu_snapshot.py` audits every positive-capacity unit labelled
CCGT or OCGT in the **December 2026 Elexon reference snapshot** against the
technical declarations valid at 09:30 UTC on 14 January 2025. It finds 60
CCGT and 30 OCGT reference units; 45 CCGT and 18 OCGT records have all core
fields plus positive MEL. `loadGasBMUSnapshot.m` can load those units without
filling missing values. Raw responses and request URLs are kept under
`data/gb/raw/elexon/thermal_params_2025_01_14/`. Because the fuel labels come
from a **later** reference snapshot, these counts are a data coverage audit,
not a complete census of the 2025 fleet. Station-to-BMU matching also needs
manual verification before allocating DUKES site capacity to individual BMUs.

The quality screen keeps complete 48-period days with nonnegative CCGT, OCGT
and COAL records. It excludes six 46/50-period clock-change days, two
incomplete days and 16 days with an adjacent CCGT jump larger than 5 GW.
Several excluded records collapse from multi-GW output to 0 and rebound within
an hour. The 5 GW rule is an **outlier screen**, not a plant ramp rating; its
excluded dates are listed in `thermal_summary.json`.

## Features extracted from data

The 2023–24 training library has 711 days; 2025 has 361 quality-screened days.

| Feature | 2023–24 training | 2025 held out |
| --- | ---: | ---: |
| CCGT mean output | 9.07 GW | 8.83 GW |
| CCGT daily energy median | 198.4 GWh | 186.8 GWh |
| CCGT daily energy 10–90% | 90.9–368.6 GWh | 90.6–386.4 GWh |
| CCGT largest observed output | 27.34 GW | 26.73 GW |
| CCGT upward positive half-hour change, 99th percentile | 2.52 GW | 2.64 GW |
| CCGT downward positive half-hour change, 99th percentile | 2.38 GW | 2.30 GW |
| OCGT largest observed output | 891 MW | 995 MW |

Daily gas output varies considerably within a month and through the day. The
monthly energy plot shows the training median and 10–90% interval against the
2025 median. Across all 2025 days, 79.2% of daily CCGT energy falls inside
the **corresponding month's** 2023–24 10–90% interval. This checks the broad
distribution, not a day-ahead forecast or a reconstruction of exact dates.
The January and July curve plot likewise illustrates variability, so one
fixed average day is too restrictive.

## Exploratory aggregate simulation model

The following older component remains useful for historical shape scenarios,
but its empirical bounds cannot serve as physical ratings in the main risk
model. `sampleThermalDay(month, weekend)` samples an entire 2023–24 CCGT/OCGT day
from the same calendar category. The two fuel curves remain paired, preserving
their observed within-day relationship. `rng(seed)` sets reproducibility.
Call `simulateThermalDay(referenceMW, requestedDeltaMW, cfg)` with two 48×2 MW
matrices (columns CCGT, OCGT). A zero request returns the sampled reference.

The controlled *correction* has first-order dynamics during each 0.5 h period:

```text
target_k = clip(requestedDelta_k, -reference_k, Pmax - reference_k)
free_end_k = target_k + (delta_end_(k-1) - target_k) exp(-dt/tau)
delta_end_k = clip(free_end_k,
                   delta_end_(k-1) - Rdown, delta_end_(k-1) + Rup)
P_k = clip(reference_k + average(delta over period), 0, Pmax)
```

The average correction uses the exact exponential integral when no bounds
activate, and a linear within-period approximation otherwise. The model
returns average MW, end-of-period MW, unmet requested MW and daily MWh.
`thermalConfig.m` sets CCGT/OCGT time constants to 30/15 minutes **as scenario
assumptions**. The correction-change envelopes use the 2023–24 observed 99th
percentiles: CCGT +2520/−2377 MW and OCGT +156/−162 MW per half-hour. The
maximum-output bounds use the largest training observations (27,339 and
891 MW). These values describe historical operations and are **not** certified
technical capabilities or installed capacities. In particular, OCGT output
reached 995 MW in held-out 2025, above the training envelope. Capacity and
response-time sensitivity should be included in later risk calculations.

The reference curve represents an already scheduled fleet dispatch, including
whatever unit commitment occurred historically. The correction model does not
resolve individual plant starts, minimum stable generation, minimum up/down
time, outages, fuel costs or location. It also cannot infer response times
from FUELHH alone: there is no paired dispatch-command series. A 30-minute
record of **average** output cannot validate second-to-minute governor or
frequency dynamics. The OCGT correction from a zero reference assumes the
necessary unit is available; this is a scenario assumption, not evidence that
an offline unit can start instantly.

For the eventual accident-probability model, a whole-system controller should
send the requested change from residual demand to this component, then count
remaining unmet supply. Historical gas dispatch must be sampled jointly or
conditioned on demand, wind and solar if estimating *unconditional* event
probabilities: independent sampling would break their real operating
correlation. This component is therefore ready for controlled supply scenarios;
probability calibration needs those joint inputs.

## Literature and how it informs this component

- [Morales-España, Latorre & Ramos (2013), *Tight and compact MILP formulation
  for the thermal unit commitment problem*, IEEE Transactions on Power Systems,
  28(4), 4897–4908](https://doi.org/10.1109/TPWRS.2013.2251373). Establishes
  unit-commitment optimization as the fuller thermal-generation treatment.
  This component keeps only an aggregate dispatched reference and output
  bounds; it does not implement their MILP.
- [Fang et al. (2018), *Hybrid component and configuration model for
  combined-cycle units in unit commitment problem*, Journal of Modern Power
  Systems and Clean Energy, 6, 1332–1337](https://doi.org/10.1007/s40565-018-0409-1).
  Shows why CCGT ramping and minimum on/off time depend on turbine components
  and operating configuration. This motivates documenting the limits of an
  aggregate model instead of calling observed fleet changes plant ratings.
- [IEEE PES (2013), *Dynamic Models for Turbine-Governors in Power System
  Studies*, PES-TR1](https://ocw.uc3m.es/pluginfile.php/542/mod_page/content/15/dynamic_models_turbine.pdf).
  Provides detailed governor/turbine dynamics. Our first-order correction is
  a deliberately reduced half-hourly approximation, not an implementation or
  calibration of the IEEE plant models.
- [Elexon Insights API, FUELHH](https://developer.data.elexon.co.uk/) supplies
  the actual aggregate generation records used for all empirical quantities.
