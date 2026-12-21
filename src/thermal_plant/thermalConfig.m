function cfg = thermalConfig()
% GB aggregate gas dispatch model. Data envelopes are from 2023-24 FUELHH.
% Response times are assumptions; half-hourly outturn cannot identify them.
cfg.dtHours = 0.5;
cfg.fuels = {'CCGT', 'OCGT'};
cfg.tauHours = [0.5, 0.25];
cfg.maxObservedMW = [27339, 891];
cfg.upCorrectionMWPerPeriod = [2520, 156];
cfg.downCorrectionMWPerPeriod = [2377, 162];
end
