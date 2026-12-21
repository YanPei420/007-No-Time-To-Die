function unit = loadDeclaredGasUnit(bmUnit, path)
% Load one dated Elexon BMU declaration; DUKES site capacity is separate.
if nargin < 2 || isempty(path)
    path = fullfile(fileparts(mfilename('fullpath')), 'data', ...
        'elexon_unit_parameters_2025_01_14.csv');
end
t = readtable(path, 'TextType', 'string');
idx = find(t.bm_unit == string(bmUnit));
if numel(idx) ~= 1
    error('Expected one declared parameter row for BMU %s', string(bmUnit));
end
unit.bmUnit = string(t.bm_unit(idx));
unit.modelClass = string(t.model_class(idx));
unit.stationName = string(t.station_name(idx));
unit.siteInstalledMW = t.dukes_2025_station_installed_mw(idx);
unit.melMW = t.mel_2025_01_14_0930_mw(idx);
unit.selMW = t.sel_mw(idx);
unit.rampUpMWPerMin = t.rure_conservative_mw_per_min(idx);
unit.rampDownMWPerMin = t.rdre_conservative_mw_per_min(idx);
unit.minZeroMin = t.minimum_zero_min(idx);
unit.minNonzeroMin = t.minimum_nonzero_min(idx);
unit.noticeFromZeroMin = t.notice_from_zero_min(idx);
if any(~isfinite([unit.melMW, unit.selMW, unit.rampUpMWPerMin, ...
        unit.rampDownMWPerMin, unit.minZeroMin, unit.minNonzeroMin, ...
        unit.noticeFromZeroMin])) || unit.melMW <= 0 || ...
        unit.selMW > unit.melMW || unit.rampUpMWPerMin <= 0 || ...
        unit.rampDownMWPerMin <= 0
    error('Incomplete or invalid declarations for BMU %s', string(bmUnit));
end
end
