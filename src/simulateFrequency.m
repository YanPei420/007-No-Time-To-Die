function out = simulateFrequency(cfg)
%SIMULATEFREQUENCY Aggregate under-frequency response after a generation loss.
% The disturbance starts at t=0. Inertia immediately slows the frequency
% fall; gas and battery follow measured frequency through limited droop
% controllers with first-order response delays. Fixed-step integration makes
% the battery energy constraint explicit at every time step.

validateattributes(cfg.f0Hz, {'numeric'}, {'scalar','positive'});
validateattributes(cfg.timeStepSec, {'numeric'}, {'scalar','positive'});
validateattributes(cfg.durationSec, {'numeric'}, {'scalar','positive'});
validateattributes(cfg.inertiaGVAs, {'numeric'}, {'scalar','positive'});
validateattributes(cfg.lossMW, {'numeric'}, {'scalar','nonnegative'});
validateattributes(cfg.loadReliefMWPerHz, {'numeric'}, {'scalar','nonnegative'});
validateattributes(cfg.gas.reserveMW, {'numeric'}, {'scalar','nonnegative'});
validateattributes(cfg.gas.droopMWPerHz, {'numeric'}, {'scalar','nonnegative'});
validateattributes(cfg.gas.responseTimeSec, {'numeric'}, {'scalar','positive'});
validateattributes(cfg.battery.maxPowerMW, {'numeric'}, {'scalar','nonnegative'});
validateattributes(cfg.battery.droopMWPerHz, {'numeric'}, {'scalar','nonnegative'});
validateattributes(cfg.battery.responseTimeSec, {'numeric'}, {'scalar','positive'});
validateattributes(cfg.battery.dischargeEfficiency, {'numeric'}, {'scalar','>',0,'<=',1});
assert(cfg.battery.minimumEnergyMWh >= 0 && ...
       cfg.battery.initialEnergyMWh >= cfg.battery.minimumEnergyMWh, ...
       'Battery initial energy must exceed its minimum energy.');

dt = cfg.timeStepSec;
n = ceil(cfg.durationSec / dt);
out.timeSec = (0:n)' * dt;
out.frequencyHz = zeros(n+1,1);
out.gasResponseMW = zeros(n+1,1);
out.batteryResponseMW = zeros(n+1,1);
out.batteryEnergyMWh = zeros(n+1,1);
out.frequencyHz(1) = cfg.f0Hz;
out.batteryEnergyMWh(1) = cfg.battery.initialEnergyMWh;

% 1 GVA s = 1000 MVA s; MW is treated as MVA at the aggregate base.
kineticEnergyMWs = 1000 * cfg.inertiaGVAs;
gasDecay = exp(-dt / cfg.gas.responseTimeSec);
batteryDecay = exp(-dt / cfg.battery.responseTimeSec);

for k = 1:n
    f = out.frequencyHz(k);
    gas = out.gasResponseMW(k);
    battery = out.batteryResponseMW(k);
    energy = out.batteryEnergyMWh(k);

    % A frequency deficit requests positive generation and battery discharge.
    frequencyDeficitHz = max(0, cfg.f0Hz - f);
    gasTarget = min(cfg.gas.reserveMW, ...
                    cfg.gas.droopMWPerHz * frequencyDeficitHz);
    energyLimitedPower = max(0, (energy - cfg.battery.minimumEnergyMWh) ...
                              * 3600 * cfg.battery.dischargeEfficiency / dt);
    batteryLimit = min(cfg.battery.maxPowerMW, energyLimitedPower);
    batteryTarget = min(batteryLimit, ...
                        cfg.battery.droopMWPerHz * frequencyDeficitHz);

    gasNext = gasTarget + (gas - gasTarget) * gasDecay;
    batteryNext = batteryTarget + (battery - batteryTarget) * batteryDecay;
    gasNext = min(max(gasNext, 0), cfg.gas.reserveMW);
    batteryNext = min(max(batteryNext, 0), batteryLimit);

    % Mean response during the step determines both energy and frequency.
    gasMean = (gas + gasNext) / 2;
    batteryMean = min((battery + batteryNext) / 2, energyLimitedPower);
    loadRelief = cfg.loadReliefMWPerHz * (cfg.f0Hz - f);
    mismatchMW = gasMean + batteryMean + loadRelief - cfg.lossMW;
    fNext = f + dt * cfg.f0Hz * mismatchMW / (2 * kineticEnergyMWs);
    energyNext = max(cfg.battery.minimumEnergyMWh, ...
                     energy - dt * batteryMean / ...
                     (3600 * cfg.battery.dischargeEfficiency));

    out.frequencyHz(k+1) = fNext;
    out.gasResponseMW(k+1) = gasNext;
    out.batteryResponseMW(k+1) = batteryNext;
    out.batteryEnergyMWh(k+1) = energyNext;
end

out.initialRoCoFHzPerSec = -cfg.f0Hz * cfg.lossMW / (2 * kineticEnergyMWs);
[out.nadirHz, idx] = min(out.frequencyHz);
out.timeToNadirSec = out.timeSec(idx);
out.finalFrequencyHz = out.frequencyHz(end);
out.batteryEnergyUsedMWh = cfg.battery.initialEnergyMWh - out.batteryEnergyMWh(end);
end
