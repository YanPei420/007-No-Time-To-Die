function checkGeneratorTrip()
%CHECKGENERATORTRIP A full unit trip and a partially affected gas pool.

loadMW = [90; 90; 90];
forecastMW = repmat(loadMW, 1, 2);
initialMW = [70; 20];
fleet.minMW = [30; 0];
fleet.maxMW = repmat([80; 100], 1, 3);
fleet.rampUpMWPerPeriod = [20; 20];
fleet.rampDownMWPerPeriod = [10; 20];
fleet.marginalCostPerMWh = [40; 100];
normal = runRollingDispatch(forecastMW, loadMW, initialMW, fleet, 0.5, ...
    shortageCostPerMWh=10000, surplusCostPerMWh=1);
outage = zeros(2, 3);
outage(1, 2) = 80;
tripped = runRollingDispatch(forecastMW, loadMW, initialMW, fleet, 0.5, ...
    shortageCostPerMWh=10000, surplusCostPerMWh=1, forcedOutageMW=outage);

tol = 1e-6;
assert(max(abs(normal.generationMW(:, 1) - tripped.generationMW(:, 1))) < tol);
assert(all(tripped.generationMW(1, 2:end) == 0));
assert(abs(tripped.forcedLossOfOutputMW(1, 2) - 80) < tol);
assert(max(abs(tripped.shortageMW - [0;60;40])) < tol);
assert(abs(tripped.unservedMWh - 50) < tol);

% A running unit inside an aggregate pool can trip even while prior total
% output is below the remaining installed ceiling.
outage(1, 2) = 30;
loss = zeros(2, 3);
loss(1, 2) = 25;
partial = runRollingDispatch(forecastMW, loadMW, [20; 70], fleet, 0.5, ...
    shortageCostPerMWh=10000, surplusCostPerMWh=1, ...
    forcedOutageMW=outage, tripOutputLossMW=loss);
assert(abs(partial.forcedLossOfOutputMW(1, 2) - 25) < tol);
assert(all(partial.generationMW(1, 2:end) <= 50 + tol));
fprintf('Trip check passed. Full trip lost 80 MW of output. Shortage by period: %.0f, %.0f, %.0f MW.\n', ...
    tripped.shortageMW);
end
