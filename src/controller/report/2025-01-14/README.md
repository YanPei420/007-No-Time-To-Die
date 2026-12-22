# GB measured-state balancing replay, 14 January 2025

This case asks how much of the observed National Demand and transmission-wind
forecast error the covered gas units could absorb using their recorded
operating states. The replay assumes the day-ahead schedule was balanced and
examines upward balancing from units with positive export PN at the start of
each half-hour. Nuclear, imports, storage and other supply remain outside the
balancing controller. The embedded wind and solar series are shown as context
because their effect already enters National Demand. The replay uses a
conditional single-day model, so its residuals describe a subset of gas supply.

## Figures and suggested captions

1. [Demand and renewable generation](01_demand_and_renewables.pdf). NESO
   day-ahead National Demand and transmission-connected wind forecasts and
   their outturns, with estimated embedded wind and PV shown separately.
2. [Declared capacity, planned and measured generation](02_fleet_capacity_and_output.pdf).
   Half-hour mean MEL, PN and B1610 output by fuel for a fixed cohort with
   all three series present throughout the day. The cohorts are 57 CCGT,
   26 OCGT and 14 nuclear BMUs. Metered MWh are divided by 0.5 h to obtain MW.
   [Elexon metered volumes](https://www.elexon.co.uk/bsc/article/bsc-insight-how-to-get-more-detailed-metered-volume-data-from-our-insights-solution/)
3. [Unit state map](03_bmu_state_map.pdf). Each row is a BMU from the 106-unit
   reference roster. Colors describe PN export and known MEL at the beginning
   of each settlement period. Zero export PN indicates the BMU is outside the
   replay's pool of already online units.
4. [Balancing need and reserve response](04_balancing_and_reserve.pdf). Realized
   and nowcast net-load error, available headroom, ramp-limited upward reach
   and activated gas reserve. The bottom panel shows the remaining upward
   need after simulated dispatch and the portion above the modeled reach of
   the covered gas fleet.

## Method and checks

- Physical records give point values and associated times. Each half-hour mean
  integrates the piecewise linear segments. If MEL records overlap, the most
  recent notification and then its sequence take priority for the descriptive
  mean. Dispatch uses the MEL at the interval start from a notification issued
  by that time. PN is the archived notification curve for the interval.
  [Elexon Section Q](https://bscdocs.elexon.co.uk/bsc-module/simple-guides/section-q-balancing-services-activities)
- The source files have complete MEL and PN for 98 BMUs. Complete metered
  output is available for 97 of those 98. The omitted metering cohort member,
  `E_BRGG-1`, has zero MEL on the day. The class ramp data use the existing
  dated Elexon declarations and the lowest positive rate per unit.
- The current nowcast comes from the previous completed period's observed
  error, with zero at midnight. The four-period solve uses a 0.75 decay for
  advisory error forecasts and holds current recognized capacity across its
  window. It applies only the first activation. The example treats previous
  period outturn as a telemetry proxy. A changed PN or MEL can reset the
  previous supplemental activation to its current admissible envelope.
- PN-positive gas units with both ramp rates contribute reserve. Nominal
  headroom is `max(0, known MEL - max(PN at start, mean PN))` for those units.
  The figure's reachable response adds the ramp that can be delivered by
  the end of the half-hour to the preceding admissible supplemental dispatch.
  The controller checks this bound, unit ramps and the window's power balance.
- We hold the rest of the balancing mix fixed and use the archived series to
  construct a one-day counterfactual. This experiment estimates neither
  nationwide loss-of-load probability nor measured unserved energy.

## Results and data

The case has 13 to 50 gas BMUs scheduled online. Between 13 and 46 have
usable ramp data at each interval. The declared upward headroom for eligible
units ranges from 112 MW to 4,869 MW. Both windows record 32 intervals where
the upward need exceeds this subset's ramp-limited reach by more than 100 MW.
The four-period window has 31.14 GWh of residual upward need and 30.49 GWh
above modeled reach. These results apply to the specified subset and control
assumptions. They do not assign the residual to load shedding.

[Interval data](intervals.csv) · [BMU states](unit_states.csv) · [Window comparison](summary.csv)
