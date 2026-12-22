# Controlled dispatch validation

This study checks that the real-time dispatch in `simulateDay.m` and the
cost in `costOfDay.m` behave as the physics says they should. It runs small
hand-built plans whose correct answer is known exactly. It uses no NESO
data and no random numbers. It does not test the forecast-error model or
the strategy search.

## Reproduction

Use base MATLAB in `power_model/`. No input data are needed.

```matlab
S = validateDispatch();                       % writes the files here
S = validateDispatch(config(), tempdir);      % or a trial run elsewhere
```

This command creates or replaces the CSV, JSON and PNG files here. It does
not call `main`, and running `main` does not run this study. `S.nFailed`
is the number of failed checks.

## What is checked

Every experiment uses one scenario with fixed wind (8,000 MW) and solar
(2,000 MW), nuclear at its 6,000 MW capacity and a flat plan unless stated.
The gas lag has time constant tau = 0.08 h and the half-hour is dt = 0.5 h.
Over the first half-hour after a requested change, the exact lag solution
delivers on average 1 - lagA = 0.840 of it. The part still missing is
lagA = (tau/dt)(1 - e^(-dt/tau)) = 0.160.

| Experiment | Set-up | Expected behaviour |
|---|---|---|
| E1 zero error | Plan from `makePlan`, scenario equal to the forecast | Simulation reproduces the plan: Pg = G, B = Bhat, E = Ehat, no unserved energy |
| E2 gas step up | +1,000 MW surprise, no battery, R = 4,000 MW | Gas follows the closed-form lag; first half-hour matches `ode45`; unserved energy equals the lag deficit |
| E3 gas step down | −1,000 MW surprise, no battery | Mirror of E2; the lag surplus is curtailed |
| E4 reserve limit | +3,000 MW surprise, R = 2,000 MW | Gas stops at G + R; 1,000 MW stays unserved |
| E5 gas floor | 2,000 MW surplus with G = 500 MW | Gas stops at Gmin; the rest is curtailed |
| E6 battery covers lag | +1,000 MW surprise, 3 GW / 10 GWh battery | Battery supplies exactly the lag deficit; energy drawn is dt·ΣB/etaD; refill and total cost match a term-by-term sum |
| E7 empty battery | Battery at Emin, plan says discharge 1,000 MW | Gas takes over within R; only the lag deficit is unserved |
| E8 full battery | Battery at Emax, plan says charge 1,000 MW | Gas backs off; only the lag surplus is curtailed |
| E9 boundary | Plan drops to Gmin while a −5,000 MW correction decays | Gas never goes below Gmin |
| E10 settling into limit | Empty battery, plan says discharge, gas still settling down after +3,000 MW | The gas excess charges the battery; nothing is curtailed |

Every experiment is also checked for ten invariants: the power balance
D = Pn + Pg + W + V + B + S − C − over, the battery energy recursion,
Emin ≤ E ≤ Emax, |B| ≤ Pb, Gmin ≤ Pg ≤ Gmax, Pg ≤ G + R, C ≤ W + V,
and no half-hour with both a shortfall and a surplus.

## Tolerances

| Quantity | Tolerance | Reason |
|---|---|---|
| Power balance, closed-form lag, physical limits | 1e-6 MW | Rounding only, on sums of about 1e4 MW |
| Battery energy and state-of-charge limits | 1e-6 MWh | Same recursion as the simulator, rounding only |
| First half-hour against `ode45` | 1e-3 MW | `ode45` runs at RelTol = AbsTol = 1e-8 on a 1,000 MW step |
| Costs | 1e-9 times the day's cost | Relative, on sums of about £1e7 |

## Findings

All 124 checks pass: 100 invariant checks and 24 experiment checks
(`validation_summary.json`). The largest invariant residual is 4.3e-13 MWh,
in the battery energy recursion of E6 (`invariant_residuals.csv`).

- The average gas response in the first half-hour of a 1,000 MW step is
  840.309 MW in the simulator and in `ode45` (difference 1.5e-7 MW). After
  that the response is complete to within 0.31 MW (`gas_step_response.csv`).
- The lag deficit and the lag surplus are both 80.0 MWh, the value the
  closed form gives for a 1,000 MW step (E2, E3, E7, E8).
- With a battery, unserved energy is zero. The battery draws 85.106 MWh,
  which is 80.0 MWh divided by etaD = 0.94. The terminal refill cost is
  £7,605, and the total cost matches the term-by-term sum exactly (E6).
- At the reserve limit, 1,000 MW stays unserved. At the gas floor, 1,500 MW
  is curtailed (E4, E5).
- In E10 the battery charges 319.4 MW in period 25, the closed-form gas
  excess, and no energy is curtailed.

The same checks detected three faults in earlier versions of the
dispatch. These results come from those earlier code versions and are
not in the files here:

- Without the battery-limit correction, gas was never asked to replace a
  planned battery output the battery could not deliver. E7 and E8 then
  gave 24,000 MWh of unserved or curtailed energy instead of 80 MWh.
- Without the boundary correction, gas fell 798 MW below Gmin in E9.
- A first version of the battery-limit correction left the battery's
  target at the unlimited plan. E10 then curtailed 160 MWh instead of 0.

## Limitations

The experiments test one scenario at a time with constant wind and solar.
They do not test the forecast-error scenarios, the strategy search, the
nuclear ramp or the xenon limit. The refill cost charges for ending the
day below the starting charge but gives no credit for ending above it.

## Interpreting the files

`experiment_settings.json` records the physical constants, tolerances and
MATLAB version. `validation_summary.json` records the number of checks and
any failures. `experiment_checks.csv` lists every check with its expected
value, simulated value, absolute error, tolerance and result.
`invariant_residuals.csv` gives the largest residual of each invariant for
each experiment.

| PNG stem | Supporting CSV stems |
|---|---|
| gas_step_response | gas_step_response |
| battery_limit_response | battery_covers_gas_lag, empty_battery_response |

The figures show the first six (gas step) or eight (battery) half-hours,
where the responses change. The CSVs hold all 48.
