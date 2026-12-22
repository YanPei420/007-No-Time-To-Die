# Balancing cost and reliability in a low-carbon power system

This MATLAB model compares four ways to plan electricity supply in Great Britain.
It uses forecast errors in demand, wind and solar to simulate how much each
plan costs and how often supply falls short on two case-study days.

## Repository guide

- [power_model/](power_model/README.md) contains the model and detailed instructions.
- [data/](data/) holds the NESO inputs and a catalogue of GB electricity data.
- [src/](src/) contains individual demand, wind, solar, nuclear and thermal generation models.
- [Rolling dispatch and day forecasts](src/controller/README.md) use the component models and dated Elexon operating data in MATLAB.
- [Data setup](docs/GB_Data_Setup.md) lists the inputs and downloads for both model paths.
- [Project report](docs/GB_Grid_Project_Report.md) describes the data, methods, results and limits of both model paths.

## MATLAB requirements

| Workflow | Requirements |
|---|---|
| Integrated S1–S4 comparison in `power_model/` | Base MATLAB R2020b or later. No additional toolboxes are needed for this workflow. |
| Rolling dispatch in `src/controller/` | MATLAB with **Optimization Toolbox**. The controller calls `linprog` to solve each dispatch window. |

## Run the integrated model

1. Unzip both archives in `data/` so `demanddata_2025.csv` and
   `embedded_archive_2025_dayahead.csv` sit beside `1b-incentive.csv`.
2. Set MATLAB's Current Folder to `power_model/` and run these commands in order.

   ```matlab
   prepareNESO('../data', 'gb_data.csv')
   main
   ```

`prepareNESO` combines the three inputs into `power_model/gb_data.csv`.
Without this file, `main` uses synthetic test data.

The documented full `main` run took about 13 minutes. It prints comparison tables in the Command Window,
saves plots in `power_model/figures/` and writes `power_model/results.mat`.

## Run the component and forecast checks

Run the component check from the repository root using the checked-in data.
It does not invoke the rolling dispatch solver.

```matlab
addpath('src')
runSeparateComponentCheck
```

The [wind build](src/wind/README.md) reads the [2025 joint error table](src/joint_forecast_errors/data/model_ready_errors_2025.csv)
directly from the checkout. To rebuild the wind data, follow the
[raw data instructions](docs/GB_Data_Setup.md). Regenerating the joint table is optional.

For the rolling dispatch checks and day forecast, install **Optimization Toolbox**
and run the following from the repository root.

```matlab
addpath('src', 'src/controller')
checkPaperDispatch
checkGeneratorTrip
runGBDayForecast("2025-12-09")
```

The forecast uses local Elexon operations data as described in the [data setup guide](docs/GB_Data_Setup.md).

## Sensitivity checks

`main` runs both checks automatically. In `config.m`, `cfg.VoLLsweep` sets the
values of lost load (VoLL) used to repeat the strategy search. By default,
the model estimates forecast bias directly from historical errors and uses
Gaussian innovations (B1). It evaluates the same plans with Student-t
innovations (B2) to check sensitivity to heavy tails.

The separate [dispatch sensitivity study](experiments/dispatch_sensitivity/README.md)
tests wind error persistence, gas response time, batteries up to 24 hours
and a credit for surplus energy at the end of the day. It includes the
evaluation results and a quick replay check. The default model is unchanged.

## NESO data sources

- [Day Ahead Half Hourly Demand Forecast Performance](https://www.neso.energy/data-portal/day-ahead-half-hourly-demand-forecast-performance/day_ahead_half_hourly_demand_forecast_performance)
- [Historic Demand Data 2025](https://www.neso.energy/data-portal/historic-demand-data/historic_demand_data_2025)
- [Embedded Solar and Wind Forecast Archive 2025](https://www.neso.energy/data-portal/embedded-wind-and-solar-forecasts/embedded_solar_and_wind_forecast_archive_2025)
