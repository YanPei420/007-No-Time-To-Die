function comparison = checkPaperDispatch()
%CHECKPAPERDISPATCH Reproduce the MW dispatch in Guo et al., Table III.

fleet.minMW = [0; 0];
fleet.maxMW = [500; 500];
fleet.marginalCostPerMWh = [25; 30];
fleet.rampUpMWPerPeriod = [500; 50];
fleet.rampDownMWPerPeriod = [500; 50];
forecast = [420, 600; 590, 600; 590, 590];
initial = [370; 50];
expected = [370, 500, 500; 50, 90, 90];

rolling = runRollingDispatch(forecast, forecast(:, 1), initial, fleet, 1);
errorMW = max(abs(rolling.generationMW - expected), [], 'all');
assert(errorMW < 1e-6, 'Paper dispatch differs by %.8g MW.', errorMW);

% Without look-ahead G2 goes to zero in period 1, so its 50 MW ramp
% leaves up to 40 MW of the revised period-2 demand unsupplied.
myopic = runRollingDispatch(forecast(:, 1), forecast(:, 1), initial, fleet, 1, ...
    shortageCostPerMWh=10000);
assert(abs(myopic.shortageMW(2) - 40) < 1e-6, 'Expected a 40 MW ramp-limited shortfall.');

comparison = table((1:3)', expected(1,:)', expected(2,:)', ...
    rolling.generationMW(1,:)', rolling.generationMW(2,:)', myopic.shortageMW, ...
    'VariableNames', {'Period','PaperG1MW','PaperG2MW','G1MW','G2MW','OnePeriodShortfallMW'});
disp(comparison);
fprintf('Paper Table III maximum dispatch error: %.8g MW.\n', errorMW);
end
