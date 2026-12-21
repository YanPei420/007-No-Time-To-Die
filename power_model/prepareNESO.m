function prepareNESO(dataFolder, outFile)
% PREPARENESO  Turn raw NESO downloads into one clean standard file.
%
%   prepareNESO('raw', 'gb_data.csv')
%
% Put these NESO Data Portal CSVs in dataFolder (names can be anything,
% the function recognises them by their columns):
%   1. "Day Ahead Half Hourly Demand Forecast Performance"
%        -> day-ahead national demand forecast + outturn (Apr 2021 onwards)
%   2. "Historic Demand Data <year>"  (one file per year)
%        -> embedded wind and solar ACTUAL (estimated) generation + capacity
%   3. "Embedded Solar and Wind Forecast Archive <year>"
%        -> embedded wind and solar FORECASTS + capacity
%
% Output columns (one row per half-hour):
%   date (yyyymmdd) | period | D_act | D_fc | Wcf_act | Wcf_fc | Vcf_act | Vcf_fc
%
% D = UNDERLYING demand = national demand + embedded wind + embedded solar,
% so solar and wind are counted exactly once (see doc section 1).
% Wcf, Vcf = capacity factors (output / installed capacity, 0..1). The model
% multiplies them by its own wind and solar capacities (config.m).
%
% NOTE: needs MATLAB (readtable / datetime). Check the printed column names
% the first time you run it: NESO sometimes renames columns between years.

if nargin < 1, dataFolder = 'raw'; end
if nargin < 2, outFile = 'gb_data.csv'; end

files = dir(fullfile(dataFolder, '*.csv'));
dem = {}; hist = {}; emb = {};
for i = 1:numel(files)
    f = fullfile(files(i).folder, files(i).name);
    T = readtable(f, 'VariableNamingRule', 'preserve');
    names = upper(string(T.Properties.VariableNames));
    if any(contains(names, 'DEMAND_FORECAST')) && any(contains(names, 'DEMAND_OUTTURN'))
        dem{end+1} = T; fprintf('Demand forecast file : %s\n', files(i).name);
    elseif any(names == "EMBEDDED_SOLAR_GENERATION")
        hist{end+1} = T; fprintf('Historic demand file : %s\n', files(i).name);
    elseif any(names == "EMBEDDED_SOLAR_FORECAST")
        emb{end+1} = T; fprintf('Embedded forecast file: %s\n', files(i).name);
    else
        fprintf('Skipped (not recognised): %s\n', files(i).name);
    end
end
assert(~isempty(dem) && ~isempty(hist) && ~isempty(emb), ...
    'Need all three kinds of NESO file in %s (see help prepareNESO).', dataFolder);

%% 1. Day-ahead demand forecast and outturn (national demand basis)
A = table();
for i = 1:numel(dem)
    T = dem{i};
    a = table();
    a.date   = toDateNum(T.(findCol(T, {'TARGETDATE', 'DATE', 'SETTLEMENT_DATE'})));
    a.period = double(T.(findCol(T, {'SETTLEMENT_PERIOD', 'SP', 'PERIOD'})));
    a.ND_fc  = double(T.(findCol(T, {'DEMAND_FORECAST'})));
    a.ND_act = double(T.(findCol(T, {'DEMAND_OUTTURN'})));
    A = [A; a]; %#ok<AGROW>
end

%% 2. Embedded wind and solar actual (estimated) generation
B = table();
for i = 1:numel(hist)
    T = hist{i};
    b = table();
    b.date   = toDateNum(T.(findCol(T, {'SETTLEMENT_DATE'})));
    b.period = double(T.(findCol(T, {'SETTLEMENT_PERIOD'})));
    b.W_act  = double(T.EMBEDDED_WIND_GENERATION);
    b.Wcap_a = double(T.EMBEDDED_WIND_CAPACITY);
    b.V_act  = double(T.EMBEDDED_SOLAR_GENERATION);
    b.Vcap_a = double(T.EMBEDDED_SOLAR_CAPACITY);
    B = [B; b]; %#ok<AGROW>
end

%% 3. Embedded wind and solar day-ahead forecasts
C = table();
for i = 1:numel(emb)
    T = emb{i};
    c = table();
    c.date   = toDateNum(T.(findCol(T, {'SETTLEMENT_DATE', 'DATE_GMT'})));
    c.period = double(T.(findCol(T, {'SETTLEMENT_PERIOD'})));
    c.W_fc   = double(T.EMBEDDED_WIND_FORECAST);
    c.Wcap_f = double(T.EMBEDDED_WIND_CAPACITY);
    c.V_fc   = double(T.EMBEDDED_SOLAR_FORECAST);
    c.Vcap_f = double(T.EMBEDDED_SOLAR_CAPACITY);
    issueCol = findCol(T, {'FORECAST_DATETIME'}, false);
    if ~isempty(issueCol)
        % Several forecasts exist per half-hour (issued hourly up to 14 days
        % ahead). Day-ahead = the latest one issued by 09:00 on the day before.
        issued = toDatetime(T.(issueCol));
        target = datetime(num2str(c.date), 'InputFormat', 'yyyyMMdd');
        gate   = target - days(1) + hours(9);
        keep   = issued <= gate;
        c = c(keep, :); issued = issued(keep);
        [~, order] = sort(issued, 'descend');
        c = c(order, :);
    else
        warning(['No Forecast_Datetime column in one archive: cannot tell which ' ...
                 'forecast was day-ahead, keeping the first per half-hour. ' ...
                 'Prefer archive years that have this column.']);
    end
    [~, first] = unique([c.date c.period], 'rows', 'stable');
    C = [C; c(first, :)]; %#ok<AGROW>
end
[~, first] = unique([C.date C.period], 'rows', 'stable');
C = C(first, :);

%% Join on (date, period) and build the standard columns
J = innerjoin(innerjoin(A, B, 'Keys', {'date', 'period'}), C, 'Keys', {'date', 'period'});
out = table();
out.date    = J.date;
out.period  = J.period;
out.D_act   = J.ND_act + J.W_act + J.V_act;     % underlying demand, actual
out.D_fc    = J.ND_fc  + J.W_fc  + J.V_fc;      % underlying demand, forecast
out.Wcf_act = J.W_act ./ J.Wcap_a;
out.Wcf_fc  = J.W_fc  ./ J.Wcap_f;
out.Vcf_act = J.V_act ./ J.Vcap_a;
out.Vcf_fc  = J.V_fc  ./ J.Vcap_f;
out = sortrows(out, {'date', 'period'});
out = rmmissing(out);
writetable(out, outFile);
fprintf('Wrote %d half-hours (%d days) to %s\n', height(out), numel(unique(out.date)), outFile);
end

function name = findCol(T, candidates, required)
% Find a column by name, ignoring case. Errors (listing the real names) if missing.
if nargin < 3, required = true; end
names = T.Properties.VariableNames;
for k = 1:numel(candidates)
    hit = find(strcmpi(names, candidates{k}), 1);
    if ~isempty(hit), name = names{hit}; return; end
end
for k = 1:numel(candidates)          % second pass: partial match
    hit = find(contains(upper(names), upper(candidates{k})), 1);
    if ~isempty(hit), name = names{hit}; return; end
end
name = '';
if required
    error('Column %s not found. Columns are: %s', strjoin(candidates, '/'), strjoin(names, ', '));
end
end

function dt = toDatetime(x)
% Forecast issue times in any common NESO format -> datetime (time zone dropped).
if isdatetime(x), dt = x; dt.TimeZone = ''; return; end
if isnumeric(x), x = string(num2str(x(:), '%.0f')); end
s = strtrim(string(x));
s = regexprep(s, '(Z|[+-]\d\d:?\d\d)$', '');   % drop "Z" or "+00:00"
s = regexprep(s, '\.\d+$', '');                % drop fractions of a second
s = strrep(s, 'T', ' ');                       % ISO "2025-01-01T05:00:00"
fmts = {'yyyy-MM-dd HH:mm:ss', 'yyyy-MM-dd HH:mm', 'dd/MM/yyyy HH:mm:ss', ...
        'dd/MM/yyyy HH:mm', 'dd-MMM-yyyy HH:mm:ss', 'yyyyMMddHHmm', 'yyyyMMddHHmmss', 'yyyy-MM-dd'};
for k = 1:numel(fmts)
    try
        dt = datetime(s, 'InputFormat', fmts{k}, 'Locale', 'en_GB');
        if ~any(isnat(dt(~ismissing(s)))), return; end
    catch
    end
end
error('Could not read forecast issue times such as "%s".', s(1));
end

function d = toDateNum(x)
% Any NESO date format -> yyyymmdd number.
if ~isdatetime(x)
    x = regexprep(strtrim(string(x)), '(T\d|\s).*$', '');   % drop any time part
    fmts = {'yyyy-MM-dd', 'dd/MM/yyyy', 'dd-MMM-yyyy', 'yyyyMMdd'};
    ok = false;
    for k = 1:numel(fmts)
        try
            y = datetime(x, 'InputFormat', fmts{k}, 'Locale', 'en_GB');
            if ~any(isnat(y(~ismissing(x)))), x = y; ok = true; break, end
        catch
        end
    end
    assert(ok, 'Could not read dates such as "%s"', x(1));
end
d = year(x) * 10000 + month(x) * 100 + day(x);
end
