function runDeclaredUnitDemo()
% Compare a committed CCGT with an OCGT starting from standby.
here = fileparts(mfilename('fullpath'));
addpath(fullfile(here, 'ccgt'), fullfile(here, 'ocgt'));
ccgt = loadDeclaredGasUnit('T_CARR-1');
ocgt = loadDeclaredGasUnit('E_BURGH-1');
ccgtFleetRecord = loadGasBMUSnapshot('T_CARR-1');
ocgtFleetRecord = loadGasBMUSnapshot('E_BURGH-1');
assert(ccgt.melMW == ccgtFleetRecord.melMW);
assert(ocgt.melMW == ocgtFleetRecord.melMW);
ccgtCommand = 300 * ones(48, 1);
ccgtCommand(17:32) = 420;
ocgtCommand = zeros(48, 1);
ocgtCommand(17:32) = 45;
ccgtOut = simulateCCGTUnit(ccgt, ccgtCommand, ...
    struct('powerMW', 300, 'onMinutes', 360, 'offMinutes', 0));
ocgtOut = simulateOCGTUnit(ocgt, ocgtCommand, ...
    struct('powerMW', 0, 'onMinutes', 0, 'offMinutes', 60));
assert(max(ccgtOut.averageMW) <= ccgt.melMW + 1e-8);
assert(max(ocgtOut.averageMW) <= ocgt.melMW + 1e-8);
assert(all(ocgtOut.minuteMW(481:492) == 0)); % NDZ = 13 min.
assert(ocgtOut.minuteMW(493) > 0);
out = table((1:48)', ccgtCommand, ccgtOut.averageMW, ...
    ocgtCommand, ocgtOut.averageMW, ...
    'VariableNames', {'period','ccgt_command_mw','ccgt_average_mw', ...
    'ocgt_command_mw','ocgt_average_mw'});
writetable(out, fullfile(here, 'data', 'declared_unit_demo.csv'));
f = figure('Visible', 'off', 'Color', 'w', 'Position', [100 100 960 600]);
tiledlayout(2, 1);
nexttile;
plot(1:48, ccgtCommand, 'k--', 1:48, ccgtOut.averageMW, 'r-', 'LineWidth', 1.5);
set(gca, 'Color', 'w', 'XColor', 'k', 'YColor', 'k');
ylabel('Carrington CCGT (MW)', 'Color', 'k'); grid on;
legend('Command', 'Average output', 'Color', 'w', 'TextColor', 'k');
nexttile;
plot(1:48, ocgtCommand, 'k--', 1:48, ocgtOut.averageMW, 'b-', 'LineWidth', 1.5);
set(gca, 'Color', 'w', 'XColor', 'k', 'YColor', 'k');
ylabel('Burghfield OCGT (MW)', 'Color', 'k');
xlabel('Settlement period', 'Color', 'k'); grid on;
legend('Command', 'Average output', 'Color', 'w', 'TextColor', 'k');
exportgraphics(f, fullfile(here, 'data', 'declared_unit_demo.png'));
close(f);
f = figure('Visible', 'off', 'Color', 'w', 'Position', [100 100 850 320]);
minutes = (475:540)';
ocgtCommandMinute = repelem(ocgtCommand, 30);
plot(minutes - 480, ocgtCommandMinute(minutes), 'k--', ...
    minutes - 480, ocgtOut.minuteMW(minutes), 'b-', 'LineWidth', 1.5);
set(gca, 'Color', 'w', 'XColor', 'k', 'YColor', 'k');
xlabel('Minutes from start of period 17', 'Color', 'k');
ylabel('Burghfield OCGT (MW)', 'Color', 'k');
legend('Command', 'Output', 'Color', 'w', 'TextColor', 'k');
grid on;
exportgraphics(f, fullfile(here, 'data', 'ocgt_start_detail.png'));
close(f);
fprintf('CCGT %.1f MWh; OCGT %.1f MWh; OCGT first nonzero minute %d\n', ...
    ccgtOut.energyMWh, ocgtOut.energyMWh, ...
    find(ocgtOut.minuteMW > 0, 1));
end
