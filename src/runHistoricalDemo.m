function summary = runHistoricalDemo(inertiaCsv, demandCsv, outputDir)
%RUNHISTORICALDEMO Compare low/high observed inertia operating points.
% The same hypothetical 1500 MW loss is applied to both points. This is a
% counterfactual simulation, not a replay of a recorded GB incident.

here = fileparts(mfilename('fullpath'));
repo = fileparts(here);
if nargin < 1 || isempty(inertiaCsv)
    inertiaCsv = fullfile(repo, 'data','gb','raw','neso','system-inertia', ...
                          'inertia_2024_2025.csv');
end
if nargin < 2 || isempty(demandCsv)
    demandCsv = fullfile(repo, 'data','gb','raw','neso', ...
                         'historic-demand-data','demanddata_2025.csv');
end
if nargin < 3 || isempty(outputDir)
    outputDir = fullfile(here, 'output');
end
assert(isfile(inertiaCsv), 'Missing inertia data: %s', inertiaCsv);
assert(isfile(demandCsv), 'Missing demand data: %s', demandCsv);
if ~isfolder(outputDir), mkdir(outputDir); end

points = loadOperatingPoints(inertiaCsv, demandCsv);
% Use only January-March 2025, where both annual files overlap.
points = points(points.date >= datetime(2025,1,1) & ...
                points.date < datetime(2025,4,1), :);
assert(height(points) > 100, 'Insufficient overlapping Q1 2025 records.');
[~, order] = sort(points.inertiaGVAs);
nPoints = numel(order);
lowIdx = order(max(1, round(0.10 * nPoints)));
highIdx = order(min(nPoints, round(0.90 * nPoints)));
chosen = points([lowIdx; highIdx], :);

cfg = frequencyConfig();
summary = table();
traces = cell(2,2);
for i = 1:2
    for j = 1:2
        c = cfg;
        c.inertiaGVAs = chosen.inertiaGVAs(i);
        if j == 1, c.battery.maxPowerMW = 0; end
        out = simulateFrequency(c);
        traces{i,j} = out;
        row = table(chosen.date(i), chosen.period(i), chosen.demandMW(i), ...
                    c.inertiaGVAs, logical(j == 2), out.initialRoCoFHzPerSec, ...
                    out.nadirHz, out.timeToNadirSec, ...
                    'VariableNames', {'date','period','demandMW','inertiaGVAs', ...
                    'batteryEnabled','initialRoCoFHzPerSec','nadirHz','timeToNadirSec'});
        summary = [summary; row]; %#ok<AGROW>
    end
end

fig = figure('Visible','off'); hold on;
styles = {'b--','b-','r--','r-'};
labels = {'Low inertia, no battery','Low inertia, battery', ...
          'High inertia, no battery','High inertia, battery'};
k = 0;
for i = 1:2
    for j = 1:2
        k = k + 1;
        plot(traces{i,j}.timeSec, traces{i,j}.frequencyHz, styles{k}, ...
             'LineWidth', 1.5);
    end
end
xlabel('Seconds after hypothetical 1500 MW loss');
ylabel('System frequency (Hz)');
title('Frequency response at observed GB inertia operating points');
legend(labels, 'Location','southeast'); grid on;
exportgraphics(fig, fullfile(outputDir, 'historical_demo.png'));
close(fig);
writetable(summary, fullfile(outputDir, 'historical_demo.csv'));
disp(summary);
end
