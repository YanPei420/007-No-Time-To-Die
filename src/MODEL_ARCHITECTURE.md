# Component model for the GB balancing study

The study uses one aggregate GB node and 48 half-hour periods. Each component
returns electrical power in MW on the same time grid. The system model combines
them before calculating shortfall, curtailment, cost and reliability. This is
the modelling boundary promised in the presentation; it does not attempt to
simulate each individual power station, turbine or PV panel.

| Report section | MATLAB module | Current equation / rule | Data status |
| --- | --- | --- | --- |
| Demand uncertainty | `fitDemandErrorOU.m`, `+components/demandError.m` | Forecast error = period mean + AR(1) residual; the half-hour AR(1) is an exact discretisation of OU | Fitted to NESO day-ahead demand errors |
| Wind | `+components/windPower.m` | Historical profile times a correlated fractional forecast-error process, clipped at zero | Historical output available; error size assumed |
| Solar PV | `+components/solarPower.m` | Historical diurnal profile times a correlated fractional forecast-error process; zero output at night | Historical output available; error size assumed |
| Nuclear | `+components/nuclearPower.m` | Fixed reference output in the base model | Historical output available; flexible dispatch is S4 |
| Thermal gas | `+components/thermalStep.m` | `tau * d(Delta P_g)/dt = u - Delta P_g`; exact average over each half-hour | Historical gas output used as setpoint; tau assumed |
| Storage | `+components/storageStep.m` | `dE/dt = -P_b/eta_d` when discharging, `dE/dt = -eta_c P_b` when charging; power and energy limits | Size and efficiencies assumed |
| Other generation | `loadBalancingDay.m` | Fixed residual supply in the reference balance | Derived from generation-mix accounting |
| System balance | `simulateBalancingDay.m` | `D = P_n + P_w + P_s + P_g + P_b + P_other + shortfall - surplus` | Checkable for every scenario and period |
| Evaluation | `balancingMetrics.m` | Operating cost, LOLP, probability of any daily shortage, EENS, curtailment | Conditional model outputs |

## Report sequence

1. **System boundary and data.** Define the single-node model, half-hour
   period, MW/MWh units and the constructed reference balance. Explain why the
   generation-mix total is only a demand proxy here.
2. **Component models.** Give the equations above, fitted parameters and
   assumed parameters separately. State the input, output and constraints of
   each component.
3. **Coupling and dispatch.** Show the power-balance equation and the order of
   decisions: reserve gas responds to the net error, then storage covers the
   remaining imbalance, then shortfall/curtailment are calculated.
4. **Strategies and experiment.** Implement S1-S4 with a common test scenario
   set. Use separate random scenarios to optimise S3/S4.
5. **Results and sensitivity.** Compare operating cost versus LOLP/EENS,
   report uncertainty intervals, then vary gas lag, storage size and the
   assumed wind/solar error fractions.

The present `runBalancingBaseline.m` implements only an illustrative reserve
sweep. It validates the component coupling and provides a base for S1-S4; it is
not the final strategy comparison. A weather-driven PV temperature/irradiance
model or turbine wind-speed power curve would require matched weather data and
adds complexity beyond the current presentation question.
