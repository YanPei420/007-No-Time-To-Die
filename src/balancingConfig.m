function cfg = balancingConfig()
% Units: MW, MWh, hours and GBP. All capacities/costs are model assumptions.
cfg.dt = 0.5;
cfg.periods = 48;
cfg.day = "2025-01-14";
cfg.fitMonth = "2025-01";
cfg.nScenarios = 500;
cfg.seed = 7;

% Only unplanned gas adjustments lag. The historical gas profile is the
% scheduled setpoint. A 30-minute time constant is an assumption from the pre.
cfg.gasTauHours = 0.5;
cfg.batteryMW = 2000;
cfg.batteryMWh = 4000;
cfg.batteryInitialFraction = 0.5;
cfg.batteryChargeEfficiency = 0.89;
cfg.batteryDischargeEfficiency = 0.89;

% No matched wind/solar forecast archive is in this repository. These are
% scenario assumptions, not fitted GB forecast-error parameters.
cfg.windErrorFraction = 0.10;
cfg.solarErrorFraction = 0.20;
cfg.renewableErrorRho = 0.8;

cfg.costGasPerMWh = 90;
cfg.costNuclearPerMWh = 10;
cfg.costReservePerMWHour = 5;
cfg.costBatteryCapacityPerMWhDay = 50;
cfg.costUnservedPerMWh = 6000;
cfg.costCurtailmentPerMWh = 5;
% A small within-period mismatch is outside this half-hour model's scope.
cfg.shortfallThresholdMW = 100;
end
