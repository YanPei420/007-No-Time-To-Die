function m = balancingMetrics(day, out, reserveMW, cfg)
% Scenario-wise estimates; daily events are independent Monte Carlo draws.
N = size(out.shortfallMW,1);
dt = cfg.dt;
eventByPeriod = out.shortfallMW > cfg.shortfallThresholdMW;
eventByDay = any(eventByPeriod,2);
unservedMWh = sum(out.shortfallMW,2)*dt;
gasMWh = sum(out.gasMW,2)*dt;
curtailedMWh = sum(out.curtailMW,2)*dt;
operatingCost = gasMWh*cfg.costGasPerMWh ...
    + sum(day.nuclearMW)*dt*cfg.costNuclearPerMWh ...
    + reserveMW*24*cfg.costReservePerMWHour ...
    + cfg.batteryMWh*cfg.costBatteryCapacityPerMWhDay ...
    + curtailedMWh*cfg.costCurtailmentPerMWh;
cost = operatingCost + unservedMWh*cfg.costUnservedPerMWh;
m.reserveMW = reserveMW;
m.periodLOLP = mean(eventByPeriod(:));
m.dayShortfallProbability = mean(eventByDay);
m.dayProbabilityCI95 = 1.96*sqrt(m.dayShortfallProbability* ...
    (1-m.dayShortfallProbability)/N);
m.EENSMWhPerDay = mean(unservedMWh);
m.EENSCI95 = 1.96*std(unservedMWh)/sqrt(N);
m.meanOperatingCostGBPPerDay = mean(operatingCost);
m.meanCostGBPPerDay = mean(cost);
m.costCI95 = 1.96*std(cost)/sqrt(N);
m.meanCurtailmentMWhPerDay = mean(curtailedMWh);
m.nScenarios = N;
end
