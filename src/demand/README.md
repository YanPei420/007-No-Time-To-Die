# Demand: National Demand (ND)

This component models **GB National Demand at the transmission boundary** in
48 half-hour settlement periods. It is a forecast-conditioned scenario model,
not a household load model or a blackout-probability estimator.

## Data and reproducibility

Run from the repository root:

Use the tracked `data/1b-incentive.csv`. The
[data setup guide](../../docs/GB_Data_Setup.md) lists its source and the related archives.

```bash
python src/demand/build_model.py
matlab -batch "addpath('src'); runSeparateComponentCheck"
```

`data/1b-incentive.csv` contains NESO's published day-ahead ND forecast and
subsequent outturn. The script retains 727 complete ordinary days from
2023–24 for fitting and 363 from 2025 for a chronological check. The 46/50
period clock-change days are excluded. The outputs are `data/daily_demand_features_2023_2025.csv`,
`data/demand_error_day_bank_2023_2025.csv`,
`data/demand_distribution_check_2025.csv`, `data/summary.json`, and
`data/demand_2025_distribution_check.png`.
After this check, the exported bank and MATLAB sampler use all 2023–25
complete days for future exploratory scenarios.

Source: [NESO day-ahead half-hourly demand forecast performance](https://www.neso.energy/data-portal/day-ahead-half-hourly-demand-forecast-performance/day_ahead_half_hourly_demand_forecast_performance).

## Model and check

For a supplied 48-period forecast, Python `sample_demand_day()` or MATLAB
`sampleDemandDay()` adds one historical
**whole-day** error path from the same month and weekday/weekend class:

`ND_outturn(t) = max(0, ND_forecast(t) + epsilon_day(t))`.

This preserves the observed persistence and within-day shape of the forecast
error. It does not require rebuilding the deterministic daily demand curve;
NESO's published forecast already supplies that information. The module also
extracts daily energy, peak level/time, maximum half-hour ramp and error size
for the report.

The 2025 held-out error MAE is **678 MW**, versus **608 MW** in 2023–24.
The 95th percentile absolute error increases from **1,678 to 1,884 MW**.
Across 2025, the scenario mean peak is 82 MW higher than observed on average;
mean daily energy is 0.77 GWh higher. These are **distribution checks**, not
same-day forecasts: the sampled error path is unknown in advance.

## Boundary for the combined risk model

ND already falls when embedded wind or solar generates. If these are modelled
as explicit supply, use the measurable proxy
`ND + embedded_wind + embedded_solar` on the demand side. The paired 2025
errors and exact identity are in
[`../joint_forecast_errors/README.md`](../joint_forecast_errors/README.md).
In a combined risk experiment, draw the demand error from that **same dated
joint scenario**, not independently from this stand-alone bank. This module
provides the demand features and an independent diagnostic of error scale.

NESO's [Historic Demand Data definitions](https://www.neso.energy/data-portal/historic-demand-data)
explain the ND boundary. The month/weekday whole-day resampling is our
project choice; no parametric paper equation is claimed.
