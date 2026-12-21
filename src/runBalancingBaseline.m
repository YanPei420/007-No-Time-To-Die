function summary = runBalancingBaseline()
% First reproducible model pass, using the same 500 random days for all plans.
cfg = balancingConfig();
day = loadBalancingDay(cfg);
fit = fitDemandErrorOU(cfg);
sc = generateBalancingScenarios(day, fit, cfg);

% Sanity check: the constructed reference balances with zero forecast errors.
zero = sc;
zero.demandErrorMW(:) = 0;
zero.windErrorMW(:) = 0;
zero.solarErrorMW(:) = 0;
check = simulateBalancingDay(day, zero, 0, cfg);
assert(max(abs(check.balanceResidualMW(:))) < 1e-8);

reserves = [0 1000 3000];
results = cell(numel(reserves),1);
for i = 1:numel(reserves)
    out = simulateBalancingDay(day, sc, reserves(i), cfg);
    results{i} = balancingMetrics(day, out, reserves(i), cfg);
end
summary = struct2table([results{:}]);
outputDir = fullfile(fileparts(mfilename('fullpath')), 'output');
if ~exist(outputDir, 'dir'); mkdir(outputDir); end
writetable(summary, fullfile(outputDir, 'balancing_baseline.csv'));
fig = figure('Visible','off', 'Color','w', 'Position',[100 100 900 650]);
layout = tiledlayout(fig, 3, 1, 'TileSpacing','compact');
nexttile(layout);
plot(reserves, summary.meanOperatingCostGBPPerDay/1e6, 'o-', 'LineWidth',1.5);
ylabel('Operating cost (million GBP/day)'); grid on;
nexttile(layout);
plot(reserves, summary.EENSMWhPerDay, 'o-', 'LineWidth',1.5);
ylabel('EENS (MWh/day)'); grid on;
nexttile(layout);
plot(reserves, summary.dayShortfallProbability, 'o-', 'LineWidth',1.5);
ylabel('P(any shortfall)'); xlabel('Gas reserve (MW)'); grid on;
title(layout, 'Illustrative January 2025 balancing scenarios');
exportgraphics(fig, fullfile(outputDir, 'balancing_baseline.png'));
close(fig);
disp(summary);
fprintf('Demand fit: %d January days, rho=%.3f, lambda=%.3f /h.\n', ...
    fit.nDays, fit.rho, fit.lambdaPerHour);
fprintf('Wind/solar forecast error fractions %.2f / %.2f are assumptions.\n', ...
    cfg.windErrorFraction, cfg.solarErrorFraction);
end
