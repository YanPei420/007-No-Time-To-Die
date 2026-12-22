# GB generation costs and forced-outage risk on 9 December 2025

The experiment conditions on the fitted demand, transmission wind, nuclear
output, gas availability and background supply for one day. It uses the
archived [day-ahead fitted forecast](../2025-12-09_forecast/README.md) without
using that day's actual generation or demand. Each realization is compared
with the same day without any new outages. The fuel and carbon inputs are
retrospective 2025 benchmarks. The forecast uses historical availability,
and the outage draws represent additional losses from that starting state.

## Results

Across 50,000 draws, 42,638 contained at least one new outage anywhere in
the modelled fleet. The simulated probability was **85.28%** with a 95%
simulation interval of 84.96–85.59%. The independent-hazard formula gives
85.45%. This high fleet probability includes failure to deliver available
capacity from gas units that may be idle, as well as losses of running
capacity.

| Daily outcome | Events / trials | Estimate | Upper limit of exact 95% CI |
| --- | ---: | ---: | ---: |
| Any half-hour supply deficit above 100 MW | 0 / 50,000 | 0% observed | 0.00738% |
| At least one outage and a supply deficit above 100 MW | 0 / 50,000 | 0% observed | 0.00738% |
| Supply deficit above 100 MW, conditional on at least one outage | 0 / 42,638 | 0% observed | 0.00865% |

No scenario had positive unserved energy. The minimum reachable margin
was 1,906 MW in the no-outage run and 1,195 MW among the outage draws.
Using each half-hour's fitted 10th-percentile gas availability also
produced zero deficits and the same minimum reachable margin. The other
profiles and outage draws were identical in this sensitivity. The
confidence limits quantify Monte Carlo sampling uncertainty given these
inputs and model assumptions. The 100 MW threshold matches the project's
half-hour loss-of-load flag.

| Technology | Variable cost (£/MWh electrical) | No-outage cost (£m/day) | Mean with outages (£m/day) |
| --- | ---: | ---: | ---: |
| CCGT | 83.98 | 11.732 | 11.756 |
| OCGT | 127.85 | 0 | 0 |
| Nuclear | 11.08 | 0.868 | 0.865 |
| **Total** | | **12.599** | **12.621** |

New outages increased mean variable production cost by **£21,137/day** on
this forecast. The CCGT fleet replaced about 290 MWh of average lost nuclear
generation. OCGT could contribute to headroom but supplied no energy in
the sampled December case. The total covers the three modelled technologies.
It uses fuel, direct operating carbon and variable O&M. Start-up, fixed O&M,
capex, market payments and lost-load valuation are outside this account.

## Outage and dispatch model

NESO's forced outage rate `q` is the long-run fraction of time spent
unavailable. Given a mean downtime `d` in hours and exponential operating
times, the hazard while available is `lambda = q / ((1 - q) * d)`.
The probability that an initially available unit enters a forced outage
in 24 hours is `1 - exp(-24 * lambda)`.
[NESO Resource Adequacy in the 2030s, Table 13](https://www.neso.energy/document/364016/download#page=59)

| Technology | Modelled units | Forced outage time fraction | Downtime | Daily probability per initially available unit |
| --- | ---: | ---: | ---: | ---: |
| CCGT | 52 | 5% | 60 h | 2.083% |
| OCGT | 22 | 8% | 60 h | 3.418% |
| Large nuclear | 9 | 5% | 168 h | 0.749% |

The gas roster uses the Elexon BM units with positive declared maximum
generation at the January 2025 snapshot and positive reference capacity.
Each nuclear station's DUKES capacity is divided equally among its two
AGR reactors or its one PWR. In each technology, reference capacities
provide relative weights that partition the fitted fleet capacity. Unit
costs allocate that period's class generation in proportion to surviving
capacity. They are model allocations using observed equipment sizes and
generic unit costs. The simulation includes all represented available
shares as eligible for a new fault and uses independent hazards without a
common-cause failure process. [Elexon BM data](https://bmrs.elexon.co.uk/balancing-mechanism-market-view), [DESNZ DUKES electricity tables](https://www.gov.uk/government/statistics/electricity-chapter-5-digest-of-united-kingdom-energy-statistics-dukes)

An outage is effective from the beginning of the half-hour containing the
drawn failure time. The published downtimes exceed 24 hours, so any capacity
lost within the day remains unavailable until the simulation ends. At each
step the controller removes lost output and redispatches the surviving
CCGT and OCGT in marginal cost order within aggregate ramp limits. Those
limits use the 99th percentile of up and down movements on the 86 complete
prior days of the same weekday/weekend type within 120 calendar days.
The dispatch assumes the event is known for the current half-hour. Nuclear
follows its fitted output scaled by its surviving fraction. Demand, wind
and background-supply forecast errors, unit commitment delays, frequency
response and transmission constraints are outside this single-day experiment.

## Cost inputs

The gas model divides gross-heat-basis fuel and carbon input costs by net
electrical efficiency on the same basis, then adds variable O&M per MWh.
The Q4 2025 mean gas price for major generators is £31/MWh thermal. The
generic CCGT and OCGT net efficiencies are 60.2% and 38.9% on a lower-heating-value
basis and multiplied by 0.90 to approximate gross-basis efficiency.
The variable O&M benchmarks are £4.44 and £4.76/MWh, expressed in the
study's 2024 prices. [DESNZ Quarterly Energy Prices, p. 15](https://assets.publishing.service.gov.uk/media/69ca357a4a06660f085443c1/quarterly-energy-prices-march-2026.pdf#page=15), [DESNZ/CEPA/GHD unabated gas study, Tables 3.2, 3.5, 3.12 and 3.15](https://www.gov.uk/government/publications/unabated-gas-cost-and-technical-assumptions)

Gas combustion uses 0.183 tCO₂/MWh thermal gross, £48/tCO₂ for the 2025
average UK ETS carbon price and £3.31/MWh thermal for Carbon Price Support.
The nuclear figure retains the project's generic £8.46/MWh fuel and
£2.62/MWh variable O&M assumptions. [DUKES 2025 annexes, A.3](https://assets.publishing.service.gov.uk/media/68dbe486dadf7616351e4c4b/DUKES_2025_Annexes_A-J.pdf#page=12), [DESNZ UK ETS price, Table 3](https://www.gov.uk/government/publications/uk-fossil-fuel-incentives-and-subsidies-inventory/uk-fossil-fuel-incentives-and-subsidies-inventory), [HMRC Carbon Price Support](https://www.gov.uk/guidance/climate-change-levy-rates), [Project cost assumptions](../../../../power_model/config.m)

## Public evidence on actual outages

- The Cabinet Office's *National Risk Register 2026* records no historical
  nationwide loss of power in Great Britain. It assigns a 1–5% five-year
  likelihood band to the reasonable worst-case non-malicious National Power
  Outage scenario. This is a planning assessment over five years. The
  forecast-specific probability of a national blackout conditional on a
  generator failure remains unidentified. It would require evidence or a
  model of transmission-system failure and cascading effects.
  [National Risk Register, p. 117](https://data.parliament.uk/DepositedPapers/Files/DEP2026-0489/National_Risk_Register_2026.pdf#page=117), [Risk Register methodology, p. 7](https://assets.publishing.service.gov.uk/media/6a7c4412aadaaddf89b6e484/A_Guide_to_the_2026_National_Risk_Register.pdf#page=7)
- The 9 August 2019 GB incident is a documented partial power disruption.
  More than one million customers were affected. The E3C report documents
  generation losses and automatic demand disconnection.
  [E3C final report](https://assets.publishing.service.gov.uk/media/5e0e1fa9e5274a0fa7b4d96a/e3c-gb-power-disruption-9-august-2019-final-report.pdf#page=4)
- Elexon's LoLP methodology documents the market's interval-by-interval
  adequacy indicator. REMIT unavailability notices can inform an empirical
  check after deduplication, classification of unplanned events and
  measurement of equipment exposure. [Elexon LoLP methodology](https://bscdocs.elexon.co.uk/bsc-module/category-3-documents/loss-of-load-probability-calculation-methodolgy-statement/v-3-0/id-66f72ea102d68a93ba9723df), [Elexon data API](https://bmrs.elexon.co.uk/api-documentation/endpoint)

## Reproduce in MATLAB

```bash
matlab -batch "addpath('src/controller'); runGBDayOutageRisk; runGBDayOutageRisk(gasAvailability='p10');"
```

The December forecasts, the thermal time series and the gas and nuclear
inventory tables are checked in. The [raw data setup guide](../../../../docs/GB_Data_Setup.md)
describes how to rebuild the forecasts and download Elexon operations data.
The stress run writes to the [separate sensitivity folder](../2025-12-09_outage_risk_p10/summary.csv).

For a check with positive events, a synthetic day left only 100 MW of gas
capacity above the scheduled requirement. The no-outage control served all
load, and 634 of 2,000 samples incurred a deficit above 100 MW after new
outages. Raising the reporting threshold removed those counted events
while preserving dispatch and costs. The unit cost ledger reconciled
with the fleet totals.

- [Daily probabilities](daily_probabilities.csv) gives event counts, denominators and exact two-sided 95% binomial intervals.
- [Daily summary](summary.csv) includes expected unserved energy, the analytic fleet outage probability and ramp assumptions.
- [Half-hour results](half_hour_risk.csv) gives forecast-based generation, mean lost capacity and shortfall for each period.
- [Cost parameters](cost_parameters.csv) gives per-MWh fuel, carbon and variable O&M rates.
- [Fleet costs](fleet_costs.csv) and [unit costs and outages](unit_costs_and_faults.csv) give reconciliation from individual units to the fleet.
- [Outage parameters](failure_parameters.csv) gives the per-technology outage assumptions and their daily probabilities.
