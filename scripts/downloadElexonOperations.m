function report = downloadElexonOperations(firstDay, lastDay, options)
%DOWNLOADEXELONOPERATIONS Cache Elexon MELS, PN and REMIT in MATLAB.
% Dates are inclusive. MELS/PN use a named roster of gas and nuclear BMUs.
% REMIT retains revisions for gas and nuclear production outages in the range.

arguments
    firstDay (1,1) string = "2025-01-01"
    lastDay (1,1) string = "2025-12-31"
    options.part (1,1) string {mustBeMember(options.part, ["all", "physical", "remit"])} = "all"
end

root = fileparts(fileparts(mfilename('fullpath')));
raw = fullfile(root, 'data', 'gb', 'raw');
first = datetime(firstDay, 'InputFormat','yyyy-MM-dd', 'Format','yyyy-MM-dd', 'TimeZone','UTC');
last = datetime(lastDay, 'InputFormat','yyyy-MM-dd', 'Format','yyyy-MM-dd', 'TimeZone','UTC');
assert(~isnat(first) && ~isnat(last) && first <= last, 'Expected an inclusive date range.');
cache = fullfile(raw, 'elexon', 'operations');
scratch = tempname;
mkdir(scratch);
cleanup = onCleanup(@() rmdir(scratch, 's')); %#ok<NASGU>
api = "https://data.elexon.co.uk/bmrs/api/v1/";
report = struct();

if options.part ~= "remit"
    roster = loadRoster(root, raw, api, scratch);
    report.physical = downloadPhysical(api, cache, scratch, first, last, roster);
end
if options.part ~= "physical"
    report.remit = downloadRemit(api, cache, scratch, first, last);
end
end

function roster = loadRoster(root, raw, api, scratch)
file = fullfile(root, 'src', 'thermal_plant', 'data', 'elexon_gas_bmu_snapshot_2025_01_14.csv');
gas = readtable(file, 'TextType','string');
referenceFile = fullfile(raw, 'reference', 'elexon_bm_units_snapshot.json');
if isfile(referenceFile)
    ref = jsondecode(fileread(referenceFile));
else
    ref = cachedRows(api + "reference/bmunits/all", ...
        fullfile(raw,'reference','elexon_bm_units_operations.json.gz'), scratch);
end
nuclear = ref(strcmp({ref.fuelType}, 'NUCLEAR'));
units = [gas.bm_unit; string({nuclear.elexonBmUnit})'];
fuel = [gas.fuel_type_reference_2026; repmat("NUCLEAR", numel(nuclear), 1)];
roster = sortrows(unique(table(units, fuel, 'VariableNames', {'BMU','Fuel'})), 'BMU');
assert(numel(unique(roster.BMU)) == height(roster), 'Conflicting fuel labels on roster.');
assert(all(matches(roster.BMU, regexpPattern("[-A-Za-z0-9_]+"))), 'Unexpected BMU identifier in roster.');
end

function summary = downloadPhysical(api, cache, scratch, first, last, roster)
folder = fullfile(cache, 'physical');
ensureFolder(folder);
writetable(roster, fullfile(folder, 'bmu_roster.csv'));
unitQuery = strjoin("bmUnit=" + roster.BMU, "&");
counts = zeros(height(roster), 2);
fileCount = zeros(1, 2);
daysSeen = false(days(last-first)+1, 2);
datasets = ["MELS", "PN"];
for start = first:caldays(7):last
    stop = min(last, start + caldays(6));
    range = string(start) + "_" + string(stop);
    for k = 1:numel(datasets)
        dataset = datasets(k);
        url = api + "datasets/" + dataset + "/stream?from=" + string(start) + ...
            "T00:00:00Z&to=" + string(stop) + "T00:00:00Z&settlementPeriodFrom=1&settlementPeriodTo=50&" + unitQuery;
        path = fullfile(folder, lower(dataset), range + ".json.gz");
        rows = cachedRows(url, path, scratch, @(r) validatePhysical(r, dataset, start, stop, roster));
        if ~isempty(rows)
            dates = unique(string({rows.settlementDate}));
            dates = datetime(dates, 'InputFormat','yyyy-MM-dd', 'TimeZone','UTC');
            daysSeen(days(dates-first)+1, k) = true;
            [~, indexes] = ismember(string({rows.bmUnit})', roster.BMU);
            counts(:, k) = counts(:, k) + accumarray(indexes, 1, [height(roster), 1]);
        end
        fileCount(k) = fileCount(k) + 1;
        fprintf('%s %s: %d records\n', dataset, range, numel(rows));
    end
end
scope = string(first) + "_" + string(last);
coverage = addvars(roster, counts(:,1), counts(:,2), 'NewVariableNames', {'MELSRows','PNRows'});
writetable(coverage, fullfile(folder, "coverage_" + scope + ".csv"));
summary = table(datasets', fileCount', sum(counts,1)', sum(daysSeen,1)', sum(counts>0,1)', ...
    'VariableNames', {'Dataset','Files','Records','DatesWithRecords','BMUsWithRecords'});
writetable(summary, fullfile(folder, "summary_" + scope + ".csv"));
disp(summary);
end

function validatePhysical(rows, dataset, first, last, roster)
if isempty(rows), return; end
date = string({rows.settlementDate});
assert(all(string({rows.dataset}) == dataset) && all(date >= string(first) & date <= string(last)) ...
    && all(ismember(string({rows.bmUnit}), roster.BMU)), 'Unexpected physical records in the API response.');
assert(all(ismember([rows.settlementPeriod], 1:50)) && all(isfinite([rows.levelFrom, rows.levelTo])), ...
    'Invalid settlement period or power level in the API response.');
end

function summary = downloadRemit(api, cache, scratch, first, last)
folder = fullfile(cache, 'remit');
ensureFolder(folder);
ids = [];
start = first;
indexFiles = 0;
while start <= last
    next = min(last + caldays(1), dateshift(start, 'start', 'month', 'next'));
    range = string(start) + "_" + string(next - caldays(1));
    url = api + "remit/list/by-event/stream?from=" + string(start) + "T00:00:00Z&to=" + string(next) + ...
        "T00:00:00Z&eventType=Production%20Unavailability&fuelType=Fossil%20Gas&fuelType=Nuclear&latestRevisionOnly=false";
    path = fullfile(folder, 'index', range + ".json.gz");
    rows = cachedRows(url, path, scratch);
    if ~isempty(rows), ids = [ids, [rows.id]]; end %#ok<AGROW>
    fprintf('REMIT index %s: %d records\n', range, numel(rows));
    indexFiles = indexFiles + 1;
    start = next;
end
ids = unique(ids);
scope = string(first) + "_" + string(last);
batchSize = 100;
detailFiles = 0;
fuels = strings(0,1);
categories = strings(0,1);
status = strings(0,1);
messageKeys = strings(0,1);
for k = 1:batchSize:numel(ids)
    batch = ids(k:min(k+batchSize-1,numel(ids)));
    url = api + "remit?" + strjoin("messageId=" + string(batch), "&");
    path = fullfile(folder, 'details', scope, "ids_" + batch(1) + "_" + batch(end) + ".json.gz");
    rows = cachedRows(url, path, scratch, @(r) validateRemit(r, batch));
    fuels = [fuels; remitText(rows, 'fuelType')]; %#ok<AGROW>
    categories = [categories; remitText(rows, 'unavailabilityType')]; %#ok<AGROW>
    status = [status; remitText(rows, 'eventStatus')]; %#ok<AGROW>
    messageKeys = [messageKeys; remitText(rows, 'mrid')]; %#ok<AGROW>
    detailFiles = detailFiles + 1;
    if mod(detailFiles, 10) == 0 || k+batchSize > numel(ids)
        fprintf('REMIT details: %d / %d messages\n', min(k+batchSize-1,numel(ids)), numel(ids));
    end
end
summary = table(indexFiles, detailFiles, numel(ids), numel(unique(messageKeys)), ...
    'VariableNames', {'IndexFiles','DetailFiles','MessageRevisions','DistinctMessageKeys'});
writetable(summary, fullfile(folder, "summary_" + scope + ".csv"));
if ~isempty(fuels)
    breakdown = groupsummary(table(fuels, categories, status, 'VariableNames', ...
        {'Fuel','UnavailabilityType','EventStatus'}), {'Fuel','UnavailabilityType','EventStatus'});
    writetable(breakdown, fullfile(folder, "breakdown_" + scope + ".csv"));
end
disp(summary);
end

function validateRemit(rows, batch)
ids = str2double(remitText(rows, 'id'));
assert(isequal(sort(ids(:))', batch), 'REMIT detail response is missing or adds message IDs.');
end

function values = remitText(rows, field)
% Revisions can omit fields or add a profile, producing heterogeneous rows.
if isstruct(rows), rows = num2cell(rows); end
values = strings(numel(rows), 1);
for k = 1:numel(rows)
    item = rows{k};
    if isfield(item, field) && ~isempty(item.(field)), values(k) = string(item.(field)); end
end
end

function rows = cachedRows(url, path, scratch, validate)
if nargin < 4, validate = @(~) []; end
if isfile(path) && isfile(path + ".meta.json")
    meta = jsondecode(fileread(path + ".meta.json"));
    if string(meta.url) == url
        unpacked = gunzip(path, scratch);
        rows = decodeRows(unpacked{1});
        delete(unpacked{1});
        validate(rows);
        return
    end
end

ensureFolder(fileparts(path));
temporary = fullfile(scratch, 'payload.json');
opts = weboptions('Timeout', 90);
for attempt = 1:4
    try
        websave(temporary, url, opts);
        rows = decodeRows(temporary);
        break
    catch err
        if attempt == 4, rethrow(err); end
        fprintf('Retry %d for %s (%s)\n', attempt, path, err.identifier);
        pause(2^attempt);
    end
end
validate(rows);
packed = gzip(temporary);
movefile(packed{1}, path, 'f');
delete(temporary);
meta.url = url;
meta.retrievedUTC = string(datetime('now', 'TimeZone','UTC', 'Format',"yyyy-MM-dd'T'HH:mm:ss'Z'"));
meta.records = numel(rows);
writelines(jsonencode(meta), path + ".meta.json");
end

function rows = decodeRows(path)
rows = jsondecode(fileread(path));
if isscalar(rows) && isstruct(rows) && isfield(rows,'data'), rows = rows.data; end
assert(isempty(rows) || isstruct(rows) || iscell(rows), 'Expected JSON records in %s.', path);
end

function ensureFolder(path)
if ~isfolder(path), mkdir(path); end
end
