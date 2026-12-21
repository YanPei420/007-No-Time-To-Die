function unit = loadGasBMUSnapshot(bmUnit, path)
% Load any complete CCGT/OCGT BMU from the 2025-01-14 Elexon snapshot.
% Missing declarations fail explicitly. Site DUKES capacity requires a
% separately verified station-to-BMU match and is not inferred here.
if nargin < 2 || isempty(path)
    path = fullfile(fileparts(mfilename('fullpath')), 'data', ...
        'elexon_gas_bmu_snapshot_2025_01_14.csv');
end
t = readtable(path, 'TextType', 'string');
idx = find(t.bm_unit == string(bmUnit));
if numel(idx) ~= 1
    error('BMU %s is absent or duplicated in the snapshot', string(bmUnit));
end
unit.bmUnit = string(t.bm_unit(idx));
unit.modelClass = string(t.fuel_type_reference_2026(idx));
unit.stationName = string(t.bm_unit_name(idx));
unit.siteInstalledMW = NaN;
unit.melMW = t.mel_mw_at_2025_01_14_0930(idx);
unit.selMW = t.sel_mw(idx);
unit.minZeroMin = t.mzt_min(idx);
unit.minNonzeroMin = t.mnzt_min(idx);
unit.noticeFromZeroMin = t.ndz_min(idx);
up = [t.rure_rate1_mw_per_min(idx), t.rure_rate2_mw_per_min(idx), ...
    t.rure_rate3_mw_per_min(idx)];
down = [t.rdre_rate1_mw_per_min(idx), t.rdre_rate2_mw_per_min(idx), ...
    t.rdre_rate3_mw_per_min(idx)];
if ~isfinite(up(1)) || ~isfinite(down(1)) || ...
        any(~isfinite([unit.melMW, unit.selMW, unit.minZeroMin, ...
        unit.minNonzeroMin, unit.noticeFromZeroMin]))
    error('BMU %s lacks one or more core technical declarations', string(bmUnit));
end
unit.rampUpMWPerMin = min(up(isfinite(up) & up > 0));
unit.rampDownMWPerMin = min(down(isfinite(down) & down > 0));
if isempty(unit.rampUpMWPerMin) || isempty(unit.rampDownMWPerMin) ...
        || unit.melMW <= 0 || unit.selMW > unit.melMW
    error('BMU %s has invalid operating limits', string(bmUnit));
end
end
