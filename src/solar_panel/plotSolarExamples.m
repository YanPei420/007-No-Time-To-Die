function plotSolarExamples()
% Plot the four paired NESO prior-noon forecast/outturn examples.
here = fileparts(mfilename('fullpath'));
file = fullfile(here, 'data', 'neso_solar_day_ahead_examples_2025.csv');
T = readtable(file);
calendar = readtable(fullfile(here, 'data', 'calendar_reconstruction_2025.csv'));
dates = unique(string(T.settlement_date), 'stable');
fig = figure('Visible','off', 'Color','w', 'Position',[100 100 1000 650]);
layout = tiledlayout(fig, 2, 2, 'TileSpacing','compact');
for i = 1:numel(dates)
    rows = T(string(T.settlement_date) == dates(i), :);
    modelRows = calendar(string(calendar.settlement_date) == dates(i), :);
    ax = nexttile(layout);
    plot(rows.settlement_period, rows.forecast_mw/1000, ...
        'Color',[0.15 0.35 0.8], 'LineWidth',1.4);
    hold on;
    plot(rows.settlement_period, rows.estimated_outturn_mw/1000, ...
        'Color',[0.85 0.35 0.1], 'LineWidth',1.4);
    plot(modelRows.settlement_period, modelRows.calendar_model_mw/1000, ...
        '--', 'Color',[0.3 0.3 0.3], 'LineWidth',1.2);
    ax.Color = 'w'; ax.XColor = 'k'; ax.YColor = 'k';
    title(dates(i), 'Color','k');
    xlabel('Settlement period', 'Color','k');
    ylabel('Solar power (GW)', 'Color','k');
    ylim([0 15]); xlim([1 max(rows.settlement_period)]); grid on;
    if i == 1
        lgd = legend('Prior-noon forecast','Estimated outturn', ...
            'Calendar baseline', ...
            'Location','northwest');
        lgd.Color = 'w'; lgd.TextColor = 'k';
    end
end
heading = title(layout, 'NESO embedded PV: forecast, calendar model and outturn');
heading.Color = 'k';
exportgraphics(fig, fullfile(here, 'data', 'solar_forecast_examples_2025.png'));
close(fig);
end
