# Dispatch sensitivity on two GB case days

These experiments test how the decisions in [the integrated model](../../power_model/README.md)
respond to four changes. S3 chooses reserve and battery settings with fixed nuclear output.
S4 can also reduce nuclear output. Each experiment changes one assumption at a time.

**Allowing longer storage did not change any of the four baseline plans.**
The result most sensitive to a modelling choice was battery sizing on the May
surplus day. Crediting energy left at midnight doubled the selected power
to the 16 GW search limit for both strategies.

![Cost changes and expected unserved energy under wind and gas sensitivity cases](results/comparison.png)

The chart shows the two physical sensitivities. Each panel has its own scale.
The wind labels give the assumed six-hour correlation. Cost intervals use
paired differences. Symmetric intervals for unserved energy can cross zero
even though energy shortfalls are nonnegative.

## Winter peak, 9 January

S3 and S4 made the same choices in every winter experiment. Both kept nuclear
output fixed. Battery power stayed at 2 GW. The cost column gives the paired
change from the £59.437 million/day baseline, with an approximate 95% half-width.

| Assumption | Reserve (GW) | Battery (h) | Cost change (£k/day) | EENS with original plan (MWh/day) | EENS after search (MWh/day) |
|---|---:|---:|---:|---:|---:|
| Baseline | 6 | 4 | 0 | 24.0 | 24.0 |
| Wind correlation 0.4165 | 5 | 4 | −18.5 ± 165.3 | 37.6 | 50.3 |
| Wind correlation 0.6470 | 5 | 4 | −76.7 ± 99.6 | 28.2 | 39.4 |
| Gas response 2.4 min | 6 | 2 | −103.2 ± 60.7 | 13.0 | 22.3 |
| Gas response 9.6 min | 6 | 4 | +93.8 ± 17.6 | 38.9 | 38.9 |
| Storage up to 24 h | 6 | 4 | 0 | 24.0 | 24.0 |
| End-of-day credit | 6 | 4 | 0 | 24.0 | 24.0 |

Shorter wind error persistence increased expected unserved energy (EENS) even
with the original plan. The search then reduced reserve by 1 GW, adding a further
11–13 MWh/day of EENS. Both wind cost intervals include zero. With faster gas
response, keeping four hours of storage gave lower EENS than the cheaper two-hour
plan. The gas comparison excludes any capital cost of changing response speed.

## Low net demand, 25 May

With the original terminal rule, neither strategy chose an added duration.
S3 retained 8 GW / 48 GWh (6 hours) and S4 retained 8 GW / 64 GWh (8 hours).
This holds for the tested grid and days only. It cannot rule out, for example,
a better nine-hour plan.

At a six-hour wind correlation of 0.4165, S4 switched from eight hours of
storage to six. On the independent sample the shorter plan cost £30.6k/day
more than keeping the original plan under the same wind assumption
(95% half-width £55.1k/day). That difference is too uncertain to establish
which plan costs less. At 0.6470, S4 retained the eight-hour plan.

Both gas response tests reproduced the May baseline costs and EENS for each
strategy. Both plans held zero upward reserve. This does not establish that
gas response time is unimportant on other days.

### Why the terminal value matters

| Strategy | Baseline cost | New plan before credit | Mean credit | New plan after credit | Mean energy above start at midnight |
|---|---:|---:|---:|---:|---:|
| S3 | £7.851m | £8.465m | £4.492m | £3.973m | 56.89 GWh |
| S4 | £5.544m | £6.670m | £4.274m | £2.397m | 54.12 GWh |

Daily costs include storage capacity charges. The credit search retained the
original eight-hour limit and selected 16 GW / 128 GWh in both cases.
Before applying the credit, the larger plans cost **more** than baseline.
The net decreases depend on being able to use the stored energy later.
They are accounting effects under the assumed future value, not realised cash
savings. Both power and duration hit the search limits. The joint effect of
widening both limits and changing terminal values remains untested.

Under the credit rule, keeping the original S4 plan would cost £4.183m/day
after credit. Re-selecting the plan reduces that figure by a further
£1.786m/day and lowers mean curtailment from 81.35 to 50.30 GWh/day.
The winter evaluation produced no credit in either strategy.

## Reproduce the results

In MATLAB, from the repository root, run:

```matlab
addpath('experiments/dispatch_sensitivity')
runDispatchSensitivity();
reviewDispatchSensitivity();
```

The first function searches the grid. The second replays the selected plans in seconds,
checks the published figures and writes the wind diagnostics and chart. To review the
checked-in results without searching again, run only the second function. Both functions
accept an optional output directory. Pass the same directory to both to keep a separate run.
The input builder extracts the tracked NESO archives into a temporary folder and requires
362 complete days. No external downloads, add-on toolboxes or synthetic data are used.

The experiment uses the original planning, dispatch, costing and metrics functions.
It never writes to `power_model/`. Run settings follow [config.m](../../power_model/config.m)
with Gaussian innovations, sample means and a value of lost load of £6,000/MWh.
The two dates are 9 January 2025 (winter peak) and 25 May 2025 (low net demand).

## What changes

| Experiment | Change from baseline | What stays fixed |
|---|---|---|
| Wind persistence | Set the six-hour correlation of latent wind errors to 0.4165 or 0.6470. | Stationary wind mean and standard deviation, correlated innovation draws, and clipping limits |
| Gas response | Halve or double the gas time constant from 4.8 minutes to 2.4 or 9.6 minutes. | Gas capacity, prices, reserve grid and dispatch equations |
| Storage duration | Add 10, 12, 16 and 24 hours to the original 1, 2, 4, 6 and 8 hour grid. | Power grid, energy and power costs, efficiencies and initial charge fraction |
| End-of-day credit | Credit usable energy above the starting charge at the off-peak gas rate. | Existing cost for ending below the starting charge, battery limits and original duration grid |

### Wind persistence

The low and high targets are the observed extrema of the four
[quarterly six-hour correlations](../../power_model/data/error_validation/quarterly_autocorrelation.csv).
At a half-hour resolution, six hours is 12 steps. For target correlation ρ, the
autoregressive coefficient is `a = ρ^(1/12)` and the innovation standard deviation
is `b = stationarySD × sqrt(1 − a²)`. This also changes the short-lag correlation.
The targets are stress cases, not new estimates of every lag.

The full-year fit used here has a theoretical six-hour correlation of 0.8556.
The 0.837 value in the original validation study comes from a different experiment
with a January–September fit and physical output limits. The [diagnostics](results/wind_diagnostics.csv)
report simulated correlations both before and after clipping. Only pairs within
the same simulated day enter the correlation calculation.

### End-of-day credit

For each simulated day, subtract `max(E_end − E_start, 0) × η_discharge × c_offpeak`
from the original cost. At 94% discharge efficiency and £84/MWh, each extra stored MWh
earns £78.96. The existing deficit charge still includes charging losses.
The credit applies during both selection and evaluation. It assumes that future
demand can absorb all deliverable excess energy at the off-peak value. A multi-day
dispatch would be needed to check that assumption.

## How to read the results

The search uses 2,000 common scenarios (seed 1). Each winning plan is then tested
on 500 fresh scenarios (seed 2). Both strategies see the same draws. The fixed-nuclear
candidates form the first slice of the S4 grid. The extended storage search reuses the
baseline scores for the original durations, retaining the original plan on a tie.
The credit experiment scores the same dispatch twice with different terminal values.

The [results table](results/results.csv) contains 28 rows. Each date and strategy has
a baseline and six alternatives. All cost fields are in thousands of pounds per day.

- `searchCostKGBP` determines the winner. `costKGBP` measures its performance on the independent evaluation sample.
- `deltaCostKGBP` compares the selected plan with the original baseline under its original assumptions. A negative change means lower cost. In the credit experiment this includes a change in the accounting rule.
- `fixedCostKGBP` and `fixedEENSMWh` apply the changed assumption to the original plan. `reselectionSavingKGBP` subtracts the new plan's cost from that fixed-plan cost under the same assumption. This isolates the value of changing the plan.
- `EENSMWh` is expected unserved energy in MWh/day. `LOLP` is the share of half-hours with more than 100 MW unserved. `curtailedMWh` is mean daily curtailment.
- `endMinusStartMWh` averages signed changes in stored energy. `creditKGBP` averages scenario-level credits, so a negative mean energy change can coexist with a positive mean credit.
- The CI fields are approximate 95% half-widths, calculated as 1.96 times the sample standard error across simulated days. Both cost differences use paired samples.

These intervals describe evaluation variability for the selected plans. They exclude
uncertainty from fitting the model, choosing the search seed or extrapolating two days
to a full year. A lower search cost does not guarantee a lower evaluation cost.
