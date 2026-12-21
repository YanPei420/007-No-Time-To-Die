function [data, solar, audit] = loadValidationData(cfg)
%LOADVALIDATIONDATA Check the prepared input against the two solar sources.
% Run from power_model. This reader expects the supplied reduced archive.
if nargin < 1, cfg = config(); end
assert(strcmp(cfg.dataFile,'gb_data.csv') && isfile(cfg.dataFile), ...
    'Run prepareNESO on the real NESO files first.');
data = loadData(cfg.dataFile);
assert(~isempty(data.date) && all(floor(data.date/10000)==2025), ...
    'Expected complete 2025 days only.');
names = fieldnames(data);
for j = 1:numel(names)
    assert(all(isfinite(data.(names{j})),'all'), 'Invalid processed input.');
end

keys = data.date * 100 + (1:48);
[a, ca] = alignSolar('../data/demanddata_2025.csv', ...
    'EMBEDDED_SOLAR_GENERATION', keys);
[f, cf] = alignSolar('../data/embedded_archive_2025_dayahead.csv', ...
    'EMBEDDED_SOLAR_FORECAST', keys);
assert(max(abs(a./ca - data.Vcf_act),[],'all') < 1e-9 && ...
       max(abs(f./cf - data.Vcf_fc),[],'all') < 1e-9, ...
       'Solar factors disagree with gb_data.csv. Check input versions.');

solar.actualCapacity = ca;
solar.forecastCapacity = cf;
solar.separate = cfg.solar.cap * (a./ca - f./cf);
solar.commonForecast = cfg.solar.cap * ((a-f)./cf);
solar.commonActual = cfg.solar.cap * ((a-f)./ca);
solar.effect = solar.separate - solar.commonForecast;
assert(max(abs(solar.effect - cfg.solar.cap*a.*(1./ca - 1./cf)),[],'all') ...
    < 1e-8, 'Solar denominator decomposition failed.');
audit.completeDays = numel(data.date);
audit.alignedPeriods = numel(keys);
audit.differentSolarCapacities = nnz(ca ~= cf);
end

function [mw, capacity] = alignSolar(file, column, keys)
opts = detectImportOptions(file,'VariableNamingRule','preserve');
opts = setvartype(opts,'SETTLEMENT_DATE','string');
opts.SelectedVariableNames = {'SETTLEMENT_DATE','SETTLEMENT_PERIOD', ...
    column,'EMBEDDED_SOLAR_CAPACITY'};
T = readtable(file,opts);
% Keep the settlement date as printed, independent of the system time zone.
dates = str2double(erase(extractBetween(T.SETTLEMENT_DATE,1,10),'-'));
period = T.SETTLEMENT_PERIOD;
assert(all(isfinite(dates) & period>=1 & period<=50 & period==fix(period)), ...
    'Invalid settlement key in %s.', file);
source = dates * 100 + period;
assert(numel(unique(source))==height(T),'Duplicate solar keys in %s.', file);
[found, idx] = ismember(keys,source);
assert(all(found,'all'),'Missing solar periods in %s.', file);
mw = T.(column)(idx);
capacity = T.EMBEDDED_SOLAR_CAPACITY(idx);
assert(all(isfinite(mw) & isfinite(capacity) & capacity>0,'all'), ...
    'Invalid solar generation or capacity in %s.',file);
end
