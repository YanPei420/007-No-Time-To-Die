# Day forecast with fitted GB components, 9 December 2025

This is a forecast case. All 48 model states are determined before the
target day's observed output is used for comparison. The calibrated mode
takes the NESO demand and wind forecasts published before the target day.
The calendar mode fits the whole profile from earlier days and needs no
target-day weather or power forecast.

## Report figures and tables

- [Fitted demand and generation](01_fitted_demand_and_generation.pdf). National
  Demand, transmission and embedded wind, embedded solar and nuclear. Shading
  gives the pointwise historical P10–P90 band of the fitted values or
  forecast residuals. These empirical bands describe scenario spread.
- [Fitted fleet and dispatch](02_fitted_fleet_and_dispatch.pdf). Expected
  aggregate capacity and online states, CCGT and OCGT commands, gas headroom
  and the model power balance. The online-count panels describe historical
  PN patterns, while the dispatch uses the fitted available capacities for
  the two gas pools.
- [Held-out comparison](03_held_out_comparison.pdf). Model curves against the
  target day's historical values. The gas panel compares the modeled
  controller schedule to historical gas generation. It reflects both forecast
  and operating-policy differences. Nuclear outturn is represented by its
  historical daily median level.

[48 half-hours](half_hour_forecast.csv) · [24 hourly means](hourly_forecast.csv) ·
[Fit dates and weights](training_days.csv) · [Held-out errors](held_out_errors.csv)

## Modeling choices

The demand, wind and nuclear fits use complete ordinary days in the previous
120 calendar days. The weekday/weekend class is held fixed, and observations
are weighted with a 45-day half-life. Day-ahead forecast errors are fitted for
each half-hour. The previously published forecasts are shifted by the fitted
mean error and clipped to the modeled output bounds. Embedded PV uses
historical capacity factors from the seasonal window within 21 calendar days
of the target and a pre-target installed-capacity estimate. The modeled net
load uses the National Demand boundary and subtracts transmission wind,
nuclear and a fitted residual supply profile. Embedded wind and PV are plotted
alongside the forecast and their contribution is already included in ND.

The MEL records are screened by their notification times at the start of each
training interval. The class availability ratio divides declared MEL by the
reference nameplate of the reporting sample, then applies that ratio to the
GB station capacity from an earlier DUKES inventory. The sample uses later
BMU classifications as a mapping proxy. A period needs at least 70% of the
reference nameplate and 95% of observed MEL units with a corresponding PN.
PN-positive BMU counts are fitted separately. Aggregate ramp bounds use the
99th percentiles of historical upward and downward movements on the fitting
days. The initial gas state uses the fitted end-of-day level, bounded by
the first interval's fitted capacity.

The controller optimizes a four-period window using the fitted net load and
gas bounds. The forecast is a single set of model states. A modeled shortfall
describes that trajectory under the aggregate assumptions. Probabilities
require sampling complete trajectories and additional validation.

## 9 December result

The fit uses 52 matched historical days and 107 seasonal solar analogs. The
calibrated case predicts National Demand of 21.1–37.0 GW, a nuclear level of
3.26 GW and gas dispatch of 0.9–9.5 GW. The model meets its predicted net load
at all 48 intervals in this case.

| Held-out half-hour MAE | Calendar fit | Published forecast | Calibrated fit |
| --- | ---: | ---: | ---: |
| National Demand | 2,788 MW | 425 MW | 410 MW |
| Transmission-connected wind | 7,099 MW | 1,236 MW | 1,291 MW |
| Embedded wind | 2,814 MW | 147 MW | 189 MW |

The main wind improvement over the calendar model comes from having a
day-ahead wind forecast. The fitted correction slightly increases wind MAE
relative to the original published forecast in this case. The calendar
baseline and its figures are in
[`../2025-12-09_calendar_forecast/`](../2025-12-09_calendar_forecast/).
