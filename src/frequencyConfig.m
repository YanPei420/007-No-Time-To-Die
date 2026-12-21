function cfg = frequencyConfig()
%FREQUENCYCONFIG Illustrative parameters for an aggregate GB frequency model.
% Power is MW, battery energy is MWh, time is seconds, inertia is GVA s.
% Replace illustrative response parameters with documented estimates before
% drawing conclusions about the real GB system.

cfg.f0Hz = 50;
cfg.timeStepSec = 0.05;
cfg.durationSec = 60;
cfg.inertiaGVAs = 150;
cfg.lossMW = 1500;
cfg.loadReliefMWPerHz = 500;

cfg.gas.reserveMW = 1200;
cfg.gas.droopMWPerHz = 3000;
cfg.gas.responseTimeSec = 4;

cfg.battery.maxPowerMW = 1000;
cfg.battery.droopMWPerHz = 4000;
cfg.battery.responseTimeSec = 0.5;
cfg.battery.initialEnergyMWh = 500;
cfg.battery.minimumEnergyMWh = 50;
cfg.battery.dischargeEfficiency = 0.94;
end
