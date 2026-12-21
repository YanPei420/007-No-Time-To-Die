function out = simulateBalancingDay(day, sc, reserveMW, cfg)
% Couple the separate load, wind, PV, nuclear, gas and storage components.
assert(reserveMW >= 0 && isscalar(reserveMW));
[N,T] = size(sc.demandErrorMW);
assert(T == cfg.periods);
energy = cfg.batteryInitialFraction*cfg.batteryMWh*ones(N,1);
gasDelta = zeros(N,1);
nuclearMW = components.nuclearPower(day.nuclearMW, N);
windMW = max(0, day.windMW + sc.windErrorMW);
solarMW = max(0, day.solarMW + sc.solarErrorMW);
demandMW = day.referenceDemandMW + sc.demandErrorMW;

out.shortfallMW = zeros(N,T);
out.curtailMW = zeros(N,T);
out.overgenerationMW = zeros(N,T);
out.gasMW = zeros(N,T);
out.batteryMW = zeros(N,T);
out.nuclearMW = nuclearMW;
out.windMW = windMW;
out.solarMW = solarMW;
out.demandMW = demandMW;
out.energyMWh = zeros(N,T+1);
out.energyMWh(:,1) = energy;
out.balanceResidualMW = zeros(N,T);

for t = 1:T
    neededGasDelta = demandMW(:,t) - (nuclearMW(:,t) + windMW(:,t) ...
        + solarMW(:,t) + day.otherMW(t) + day.gasMW(t));
    [gasMW, gasDelta] = components.thermalStep(day.gasMW(t), ...
        neededGasDelta, gasDelta, reserveMW, cfg);
    [battery, energy] = components.storageStep(energy, ...
        demandMW(:,t) - (nuclearMW(:,t) + windMW(:,t) ...
        + solarMW(:,t) + day.otherMW(t) + gasMW), cfg);

    residual = demandMW(:,t) - (nuclearMW(:,t) + windMW(:,t) ...
        + solarMW(:,t) + day.otherMW(t) + gasMW + battery);
    renewableActual = windMW(:,t) + solarMW(:,t);
    out.shortfallMW(:,t) = max(residual,0);
    out.curtailMW(:,t) = min(max(-residual,0), renewableActual);
    out.overgenerationMW(:,t) = max(-residual,0) - out.curtailMW(:,t);
    out.gasMW(:,t) = gasMW;
    out.batteryMW(:,t) = battery;
    out.energyMWh(:,t+1) = energy;
    out.balanceResidualMW(:,t) = residual;
end
assert(all(out.energyMWh(:) >= -1e-7) && ...
    all(out.energyMWh(:) <= cfg.batteryMWh+1e-7), ...
    'Storage energy left its physical limits.');
assert(all(out.gasMW(:) >= -1e-7), 'Negative gas output.');
end
