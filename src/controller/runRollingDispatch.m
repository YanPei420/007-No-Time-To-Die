function trace = runRollingDispatch(forecastMW, realizedMW, initialMW, fleet, dtHours, options)
%RUNROLLINGDISPATCH Execute one decision per row of the forecast matrix.
% Row t gives forecasts for t, t+1, ... as known at decision t. Realized
% net load is read only for scoring after the command has been selected.
% Fleet bounds can be static or supplied per interval as N-by-T matrices.

arguments
    forecastMW (:,:) double {mustBeNonempty}
    realizedMW (:,1) double {mustBeFinite, mustBeNonempty}
    initialMW (:,1) double {mustBeFinite, mustBeNonnegative, mustBeNonempty}
    fleet (1,1) struct
    dtHours (1,1) double {mustBeFinite, mustBePositive}
    options.shortageCostPerMWh (1,1) double {mustBePositive} = Inf
    options.surplusCostPerMWh (1,1) double {mustBePositive} = Inf
    options.forcedOutageMW (:,:) double {mustBeFinite, mustBeNonnegative} = []
    options.tripOutputLossMW (:,:) double {mustBeFinite, mustBeNonnegative} = []
end

[periods, horizon] = size(forecastMW);
assert(numel(realizedMW) == periods, 'Forecast and realized load must span the same day.');
units = numel(initialMW);
outages = tripMatrix(options.forcedOutageMW, units, periods);
outputLosses = tripMatrix(options.tripOutputLossMW, units, periods);
assert(all(outputLosses <= outages, 'all'), 'A trip output loss cannot exceed the capacity lost at that boundary.');
trace.generationMW = zeros(units, periods);
trace.forcedLossOfOutputMW = zeros(units, periods);
trace.availableMaxMW = zeros(units, periods);
trace.shortageMW = zeros(periods, 1);
trace.surplusMW = zeros(periods, 1);
trace.plannedShortageMW = zeros(periods, 1);
trace.reachableCapacityMW = zeros(periods, 1);
trace.generationCost = 0;
previousMW = initialMW;
unavailableMW = zeros(units, 1);
for t = 1:periods
    active = t:min(periods, t + horizon - 1);
    limits = fleet;
    if size(fleet.minMW, 2) > 1, limits.minMW = fleet.minMW(:, active); end
    if size(fleet.maxMW, 2) > 1, limits.maxMW = fleet.maxMW(:, active); end
    % Newly lost capacity becomes visible at the current decision boundary.
    % Only the affected units bypass the normal ramp for the forced loss.
    tripped = outages(:, t) > 0;
    unavailableMW = unavailableMW + outages(:, t);
    limits.maxMW = max(0, limits.maxMW - unavailableMW);
    affected = unavailableMW > 0;
    if any(affected)
        if size(limits.minMW, 2) < size(limits.maxMW, 2)
            limits.minMW = repmat(limits.minMW, 1, size(limits.maxMW, 2));
        end
        limits.minMW(affected, :) = min(limits.minMW(affected, :), limits.maxMW(affected, :));
    end
    postTripMW = previousMW;
    postTripMW(tripped) = min(limits.maxMW(tripped, 1), ...
        max(0, previousMW(tripped) - outputLosses(tripped, t)));
    trace.forcedLossOfOutputMW(:, t) = previousMW - postTripMW;
    trace.availableMaxMW(:, t) = limits.maxMW(:, 1);
    % Upper bound for this interval from the preceding dispatch. It assumes
    % all included capacity is available and ignores delivery within the step.
    trace.reachableCapacityMW(t) = sum(min(limits.maxMW(:, 1), ...
        postTripMW + fleet.rampUpMWPerPeriod(:)));
    plan = dispatchWindow(forecastMW(t, 1:numel(active))', postTripMW, limits, dtHours, ...
        shortageCostPerMWh=options.shortageCostPerMWh, surplusCostPerMWh=options.surplusCostPerMWh);
    previousMW = plan.generationMW(:, 1);
    trace.generationMW(:, t) = previousMW;
    trace.plannedShortageMW(t) = plan.shortageMW(1);
    imbalanceMW = realizedMW(t) - sum(previousMW);
    trace.shortageMW(t) = max(imbalanceMW, 0);
    trace.surplusMW(t) = max(-imbalanceMW, 0);
    trace.generationCost = trace.generationCost + dtHours * fleet.marginalCostPerMWh(:)' * previousMW;
end
trace.unservedMWh = dtHours * sum(trace.shortageMW);
end

function values = tripMatrix(values, units, periods)
if isempty(values)
    values = zeros(units, periods);
end
assert(isequal(size(values), [units, periods]), 'Trip inputs must have one row per unit and one column per period.');
end
