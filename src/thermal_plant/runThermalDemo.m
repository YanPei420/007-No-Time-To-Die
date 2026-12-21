function runThermalDemo()
% Reproducible one-day scenario and basic invariant checks.
rng(7);
cfg = thermalConfig();
[referenceMW, sampledDate] = sampleThermalDay(1, 0);
zero = simulateThermalDay(referenceMW, zeros(48, 2), cfg);
assert(max(abs(zero.averageMW(:) - referenceMW(:))) < 1e-8);
request = zeros(48, 2);
request(17:32, 1) = 4000;
request(20:27, 2) = 300;
response = simulateThermalDay(referenceMW, request, cfg);
assert(all(response.averageMW(:) >= 0));
assert(all(max(response.averageMW, [], 1) <= cfg.maxObservedMW + 1e-8));
folder = fullfile(fileparts(mfilename('fullpath')), 'data');
out = table((1:48)', referenceMW(:, 1), response.averageMW(:, 1), ...
    referenceMW(:, 2), response.averageMW(:, 2), ...
    response.unmetAverageMW(:, 1), response.unmetAverageMW(:, 2), ...
    'VariableNames', {'period','ccgt_reference_mw','ccgt_simulated_mw', ...
    'ocgt_reference_mw','ocgt_simulated_mw', ...
    'ccgt_unmet_mw','ocgt_unmet_mw'});
writetable(out, fullfile(folder, 'thermal_demo.csv'));
f = figure('Visible', 'off', 'Color', 'w', 'Position', [100, 100, 1000, 620]);
tiledlayout(2, 1);
nexttile;
plot(1:48, referenceMW(:, 1) / 1000, 'k-', 1:48, ...
    response.averageMW(:, 1) / 1000, 'r-', 'LineWidth', 1.6);
set(gca, 'Color', 'w', 'XColor', 'k', 'YColor', 'k');
ylabel('CCGT (GW)', 'Color', 'k');
legend('Sampled reference', 'Controlled output', 'Color', 'w', 'TextColor', 'k');
grid on;
title(['Sampled dispatch: ', char(string(sampledDate))], 'Color', 'k');
nexttile;
plot(1:48, referenceMW(:, 2), 'k-', 1:48, ...
    response.averageMW(:, 2), 'b-', 'LineWidth', 1.6);
set(gca, 'Color', 'w', 'XColor', 'k', 'YColor', 'k');
ylabel('OCGT (MW)', 'Color', 'k'); xlabel('Settlement period', 'Color', 'k');
legend('Sampled reference', 'Controlled output', 'Color', 'w', 'TextColor', 'k');
grid on;
exportgraphics(f, fullfile(folder, 'thermal_demo.png'));
close(f);
fprintf('Sampled day: %s; CCGT energy: %.1f GWh; OCGT energy: %.1f MWh\n', ...
    char(string(sampledDate)), response.energyMWh(1) / 1000, response.energyMWh(2));
end
