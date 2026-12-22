# Rolling economic dispatch controller

The MATLAB controller implements the rolling-window economic dispatch in
Section III of Guo, Chen and Tong's *Pricing Multi-Interval Dispatch under
Uncertainty, Part I*. The model minimizes generation cost over the forecast
window subject to power balance, unit output limits and inter-period ramps.
It executes the first dispatch, carries that output into the next solve and
repeats with the next available forecast. [Paper, Eq. (3) and Table III](https://doi.org/10.1109/TPWRS.2021.3055730)

## Run the checks

Run from the repository root with MATLAB and Optimization Toolbox (`linprog`).

```bash
matlab -batch "addpath('src/controller'); checkPaperDispatch; checkGeneratorTrip; runGBControllerExample;"
```

`checkPaperDispatch` uses the two published generators, initial outputs and
rolling forecasts from Table III. We obtain the same dispatch at all three
steps. The maximum absolute output difference is **0 MW**. With the same
inputs and a one-period window, G2 is at zero after the first decision and can
ramp by only 50 MW in the second interval. This produces a 40 MW shortfall in
the second interval. This one-period run is our comparison. The published
comparison includes market pricing; we reproduce only the dispatch columns.

`checkGeneratorTrip` verifies that an unannounced unit trip is applied at its
event boundary, leaves the other unit's ramp intact, and gives shortages of
0, 60 and 40 MW in the three-interval example. It also exercises an explicit
loss of output within an aggregate gas pool.

`runGBControllerExample` exercises the controller for all 48 periods of
14 January 2025. Pass a string array of dates to replay several days.
The positive schedule gap compares the selected schedule with subsequent
demand and wind estimates. It includes forecast misses that could have
been corrected by actions within the half-hour in real operations.

```matlab
[intervals, summary] = runGBControllerExample(["2025-01-14", "2025-04-01", ...
    "2025-07-01", "2025-10-01", "2025-12-09"]);
[~, snapshot] = runGBControllerExample(capacityBasis="snapshot");
[~, reduced] = runGBControllerExample(availabilityFraction=[0.90; 0.90]);
[intervals, summary] = runGBControllerExample(inputSource="raw");
```

The replay also compares realized net load with the sum of the gas output
reachable from the preceding dispatch under the model's ramp and capacity
limits. This upper bound assumes the included gas capacity can respond
within the interval. On 14 January the old snapshot gives 298.5 MWh above
that bound, and the full installed-capacity and 90% availability scenarios
both give 0 MWh above it. Both windows give the same result within each
case. These are conditional scenarios with a fixed remainder of supply.

## Controller interface

- `dispatchWindow` accepts net-load forecasts in MW, the most recently
  delivered generation per unit, output bounds, ramp limits in MW per
  interval, marginal costs per MWh and the interval duration in hours. It
  returns unit commands and forecast shortage/surplus for the full window.
- `runRollingDispatch` accepts a matrix of forecast vintages, one row per
  decision. The first column is the current nowcast. Subsequent columns are
  forecasts of future periods as known at that decision. The realized net
  load is used after selecting the current command to score the schedule.
- The paper example uses hard power balance. For risk scenarios, finite
  shortage and surplus penalties add slacks so a physical shortage is
  reported as a quantity in MW. When the cost solution sheds load in the
  first period, the solver first minimizes that period's shortage and then
  re-optimizes cost subject to that amount.
- The caller supplies availability and committed operating limits. A
  compatible set of bounds and ramps is required. The controller assumes
  each dispatch command is delivered at the half-hour scale in the replay.
  Startup notice, minimum on/off times, and explicit minute-level delivery
  belong to a commitment or plant simulator. `dispatchWindow` can also be
  called with a measured previous output from such a simulator.
- `forcedOutageMW` gives **new** capacity lost at each boundary, one row per
  unit or pool and one column per interval. Losses accumulate for the day and
  become known at the boundary where they occur. The solver starts from the
  post-trip output and applies the usual ramp limits from that state.
  `tripOutputLossMW` optionally gives the immediate generation lost when a
  running unit trips inside a pool. With only the capacity loss specified,
  previous output is reduced as far as needed to respect the new ceiling.
  Both controllers receive the same event. Each replay date starts with
  its own initial state. The trip inputs specify consequences without a
  statistical model for when trips occur.

## Daily forced outages and generator costs

`runGBDayOutageRisk` uses the fitted half-hour forecast and draws independent
new equipment outages. It reports the probability of one or more outages,
the probability of any half-hour supply deficit above 100 MW, the conditional
probability given an outage, and production costs by technology and unit.
The outcome is a generation-adequacy measure for the target day. A
transmission-system blackout has separate evidence and a different event
definition. [Model, results and public sources](report/2025-12-09_outage_risk/README.md)

```bash
matlab -batch "addpath('src/controller'); runGBDayOutageRisk;"
```

## How the GB example uses data

The sample reads NESO demand forecast and outturn from `data/1b-incentive.csv`,
paired transmission-wind MW from the wind component, and nuclear daily
medians and gas outturn from the component tables. It works on the National
Demand boundary, so embedded wind and solar are already reflected in ND.
The previous week's same weekday provides a background supply profile
inferred from ND after subtracting transmission wind, nuclear, CCGT and OCGT.
The previous day's nuclear median is the forecast. The target day's median
is used in scoring. An illustrative nowcast adds only the most recently
completed period's demand and transmission-wind forecast error to the
current interval. [NESO demand definitions](https://www.neso.energy/document/370411/download#page=41)

The installed case scales the two gas pools using the year in the DESNZ
DUKES 5.11 station inventory for Great Britain. The 2025 worksheet lists
29,174 MW of CCGT and 1,767 MW of natural-gas single-cycle plant. The latter
is a peaking-capacity proxy. The full single-cycle group includes 763 MW
of diesel/gas-oil plant. The model uses the same Elexon snapshot to estimate
class-level ramp capability per MW in both cases. Availability fractions
apply to capacity and ramp capability, with full nameplate availability
as the default ceiling scenario and 90% as an illustrative sensitivity.
The old snapshot case uses 22,333 MW CCGT and 1,061 MW OCGT from its covered
BM units. Each case assumes its available capacity can be dispatched from
zero. [DESNZ DUKES, electricity tables](https://www.gov.uk/government/statistics/electricity-chapter-5-digest-of-united-kingdom-energy-statistics-dukes)

The MATLAB `inputSource="raw"` option rebuilds the 2025 wind, thermal and
nuclear time series in memory using the two tracked NESO ZIP files, the
local NESO transmission-wind forecast cache and the twelve local Elexon
FUELHH monthly archives. Capacity and unit technical declarations still
come from the repository's inventory and snapshot tables. The default
`inputSource="tables"` uses the checked-in time series. Both paths run in MATLAB.

Estimating GB loss-of-load probability requires dated fleet availability
and commitment, a model of balancing within each interval, and evaluation
over multiple matched scenarios. The next data inputs are half-hour MEL and
FPN by BM unit, unit identifiers and dynamic parameters, and planned versus
forced outages with effective time and lost capacity. [Elexon LOLP inputs](https://bscdocs.elexon.co.uk/bsc-module/category-3-documents/loss-of-load-probability-calculation-methodolgy-statement)

## Download historical operations data

From the repository root, use MATLAB to download the 2025 Elexon archives.
The [data setup guide](../../docs/GB_Data_Setup.md) lists the source files
needed by each controller example.
The download can resume from cached files. `part="physical"` or
`part="remit"` runs only one section, and two inclusive dates can select a
shorter run.

```bash
matlab -batch "addpath('scripts'); downloadElexonOperations;"
```

Files are saved under `data/gb/raw/elexon/operations/`, which is a local Git
ignored cache. `physical/` contains the weekly `MELS` and `PN` streams, the
query roster and per-BMU coverage. The roster uses gas and nuclear labels
from a later reference snapshot, so some listed units have zero coverage
in 2025. The records describe MW segments within a settlement
period and can have more than one row for a BMU and period. Historical
`PN` is the notification stream exposed by Elexon. Its timestamps give
effective intervals. Reconstructing earlier versions would require their
submission timestamps. [Elexon Balancing Mechanism data](https://bmrs.elexon.co.uk/balancing-mechanism-market-view)

`remit/` contains monthly event indexes and the requested message details
for fossil gas and nuclear production unavailability. Each request saves
its URL, retrieval time and record count in a sidecar. The message counts
include revisions, planned work and cancelled or dismissed notices. Trip
rate estimation requires resolving revisions, mapping the notices to units,
and measuring operating exposure. [Elexon REMIT API](https://bmrs.elexon.co.uk/api-documentation/endpoint/REMIT)

## Measured-state replay for the report

```bash
matlab -batch "addpath('src/controller'); runGBMeasuredStateReplay;"
```

The replay uses the downloaded MEL and PN streams and the local B1610 metered
generation archive. It exports 48-period and BMU-level tables and four
figures as PDF and PNG. The case configuration, results and report captions
are in [`report/2025-01-14/README.md`](report/2025-01-14/README.md).

## Predict a day using fitted models

```matlab
addpath('src/controller')
runGBDayForecast("2025-12-09")
runGBDayForecast("2025-12-09", basis="calendar", verifyOutturn=false)
```

`runGBDayForecast` fits the pre-target history and produces 48 half-hour states
and 24 hourly averages. In the default mode, it corrects previously published
NESO day-ahead demand and wind forecasts using past error profiles. The
calendar mode needs only the target date and historical data. The two modes
use fitted PV, nuclear, gas availability, online counts and background supply
profiles. The rolling controller returns the CCGT and OCGT dispatch from
those inputs. The target outturn is read for scoring the fitted result when
`verifyOutturn` is enabled. The included example and report captions are in
[`report/2025-12-09_forecast/README.md`](report/2025-12-09_forecast/README.md).
