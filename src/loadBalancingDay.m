function day = loadBalancingDay(cfg)
% A self-consistent reference balance from the NESO generation-mix series.
% GENERATION is treated as the reference demand proxy. Historical STORAGE is
% removed so the simulated battery is not counted twice. This is an illustrative
% operating point, not an observed day-ahead schedule or an actual demand label.
root = fileparts(fileparts(mfilename('fullpath')));
file = fullfile(root, 'data', 'gb', 'raw', 'neso', ...
    'historic-generation-mix', 'df_fuel_ckan.csv');
opts = detectImportOptions(file);
opts.SelectedVariableNames = {'DATETIME','GAS','NUCLEAR','WIND','WIND_EMB', ...
    'SOLAR','STORAGE','GENERATION'};
raw = readtable(file, opts);
dates = extractBefore(string(raw.DATETIME), 11);
rows = raw(dates == cfg.day, :);
assert(height(rows) == cfg.periods, 'Expected 48 generation-mix rows on %s.', cfg.day);

day.time = (0:cfg.periods-1) * cfg.dt;
day.gasMW = rows.GAS';
day.nuclearMW = rows.NUCLEAR';
day.windMW = (rows.WIND + rows.WIND_EMB)';
day.solarMW = rows.SOLAR';
day.referenceDemandMW = (rows.GENERATION - rows.STORAGE)';
day.otherMW = day.referenceDemandMW - day.gasMW - day.nuclearMW ...
    - day.windMW - day.solarMW;
assert(all(isfinite(day.referenceDemandMW)) && all(day.otherMW >= -1), ...
    'Generation-mix fields do not form the expected reference balance.');
day.source = file;
end
