function result = simulateThermalDay(referenceMW, requestedDeltaMW, cfg)
% Controlled aggregate output around a sampled dispatch reference.
% Inputs are 48x2 matrices [CCGT, OCGT] in MW, one row per half hour.
% The correction follows a first-order response with an empirical
% per-period change envelope and output bounds. No unit starts are modeled.
if nargin < 3 || isempty(cfg), cfg = thermalConfig(); end
if ~isequal(size(referenceMW), [48 2]) || ...
        ~isequal(size(requestedDeltaMW), [48 2])
    error('referenceMW and requestedDeltaMW must both be 48x2');
end
if any(~isfinite(referenceMW(:))) || any(~isfinite(requestedDeltaMW(:))) ...
        || any(referenceMW(:) < 0)
    error('Inputs must be finite and reference output nonnegative');
end
if any(cfg.tauHours <= 0) || cfg.dtHours <= 0
    error('Time constants and dtHours must be positive');
end
averageMW = zeros(48, 2);
endMW = zeros(48, 2);
endDelta = zeros(1, 2);
for k = 1:48
    for j = 1:2
        ref = referenceMW(k, j);
        target = min(cfg.maxObservedMW(j) - ref, ...
            max(-ref, requestedDeltaMW(k, j)));
        old = endDelta(j);
        decay = exp(-cfg.dtHours / cfg.tauHours(j));
        freeEnd = target + (old - target) * decay;
        proposed = min(old + cfg.upCorrectionMWPerPeriod(j), ...
            max(old - cfg.downCorrectionMWPerPeriod(j), freeEnd));
        new = min(cfg.maxObservedMW(j) - ref, max(-ref, proposed));
        if abs(new - freeEnd) < 1e-9
            avgDelta = target + (old - target) * ...
                cfg.tauHours(j) / cfg.dtHours * (1 - decay);
        else
            % Linear within-period interpolation after a bound is active.
            avgDelta = (old + new) / 2;
        end
        averageMW(k, j) = min(cfg.maxObservedMW(j), ...
            max(0, ref + avgDelta));
        endMW(k, j) = ref + new;
        endDelta(j) = new;
    end
end
result.referenceMW = referenceMW;
result.requestedDeltaMW = requestedDeltaMW;
result.averageMW = averageMW;
result.endMW = endMW;
result.unmetAverageMW = referenceMW + requestedDeltaMW - averageMW;
result.energyMWh = sum(averageMW, 1) * cfg.dtHours;
end
