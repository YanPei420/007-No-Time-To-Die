function history = loadGBGasTrainingStates(dataRoot, unitParameters, firstDay, lastDay)
%LOADGBGASTRAININGSTATES Aggregate known-at-start MEL and PN on ordinary days.
% Retain the reference nameplate of the reporting cohort for normalization.

folder = fullfile(dataRoot,'gb','raw','elexon','operations','physical');
temp = tempname;
mkdir(temp);
cleanup = onCleanup(@() rmdir(temp,'s')); %#ok<NASGU>
mel = readPeriodStarts(folder,'mels',firstDay,lastDay,unitParameters,temp);
pn = readPeriodStarts(folder,'pn',firstDay,lastDay,unitParameters,temp);
[~,match] = ismember(mel(:,{'Date','Period','Unit'}),pn(:,{'Date','Period','Unit'}),'rows');
hasPN = match>0;
mel.Online = zeros(height(mel),1);
mel.Online(hasPN) = pn.Level(match(hasPN)) > 0;
mel.Fuel = unitParameters.fuel_type_reference_2026(mel.Unit);
mel.RatedMW = unitParameters.reference_2026_generation_capacity_mw(mel.Unit);
mel.Level = max(0,mel.Level);

[group,date,period,fuel] = findgroups(mel.Date,mel.Period,mel.Fuel);
available = splitapply(@sum,mel.Level,group);
rated = splitapply(@sum,mel.RatedMW,group);
online = splitapply(@sum,mel.Online,group);
pnCount = splitapply(@sum,hasPN,group);
members = splitapply(@numel,mel.Unit,group);
coverage = zeros(size(rated));
for fuelClass = ["CCGT","OCGT"]
    selected = fuel==fuelClass;
    nameplate = sum(unitParameters.reference_2026_generation_capacity_mw( ...
        unitParameters.fuel_type_reference_2026 == fuelClass));
    coverage(selected) = rated(selected)/nameplate;
end
% Require a stable share of MW and PN coverage by row count in each class.
eligible = coverage >= 0.70 & pnCount >= 0.95*members & rated > 0;
assert(any(eligible & fuel=="CCGT") && any(eligible & fuel=="OCGT"), ...
    'Insufficient class coverage. Peak nameplate coverage CCGT %.1f%%, OCGT %.1f%%.', ...
    100*max([0;coverage(fuel=="CCGT")]),100*max([0;coverage(fuel=="OCGT")]));
state = table(date(eligible),period(eligible),fuel(eligible), ...
    min(1,available(eligible)./rated(eligible)),online(eligible), ...
    'VariableNames',{'Date','Period','Fuel','Availability','OnlineUnits'});
ccgt = state(state.Fuel=="CCGT",{'Date','Period','Availability','OnlineUnits'});
ocgt = state(state.Fuel=="OCGT",{'Date','Period','Availability','OnlineUnits'});
ccgt = renamevars(ccgt,{'Availability','OnlineUnits'},{'CCGTFraction','CCGTOnline'});
ocgt = renamevars(ocgt,{'Availability','OnlineUnits'},{'OCGTFraction','OCGTOnline'});
history = innerjoin(ccgt,ocgt,'Keys',{'Date','Period'});
end

function out = readPeriodStarts(folder,dataset,firstDay,lastDay,params,temp)
files = dir(fullfile(folder,dataset,'*.json.gz'));
names = string({files.name});
fileStart = extractBefore(names,11);
fileEnd = extractBetween(names,12,21);
selected = find(fileEnd>=firstDay & fileStart<=lastDay);
assert(~isempty(selected),'No %s files cover the training interval.',dataset);
pieces = cell(numel(selected),1);
floorDate = datetime(firstDay,'InputFormat','yyyy-MM-dd','TimeZone','Europe/London');
for k = 1:numel(selected)
    file = files(selected(k));
    unpacked = gunzip(fullfile(file.folder,file.name),temp);
    rows = jsondecode(fileread(unpacked{1}));
    delete(unpacked{1});
    d = string({rows.settlementDate})';
    [known,units] = ismember(string({rows.bmUnit})',params.bm_unit);
    period = [rows.settlementPeriod]';
    keep = known & d>=firstDay & d<=lastDay & period>=1 & period<=50;
    d = d(keep);
    rows = rows(keep);
    units = units(keep);
    period = period(keep);
    [dates,~,ix] = unique(d);
    begins = datetime(dates,'InputFormat','yyyy-MM-dd','TimeZone','Europe/London');
    ordinary = hours(begins+caldays(1)-begins)==24;
    start = begins(ix) + minutes((period-1)*30);
    start.TimeZone = 'UTC';
    start.Format = "yyyy-MM-dd'T'HH:mm:ss'Z'";
    labels = string(start);
    from = string({rows.timeFrom})';
    to = string({rows.timeTo})';
    valid = ordinary(ix) & period<=48 & from<=labels & to>labels;
    if strcmp(dataset,'mels')
        notification = string({rows.notificationTime})';
        sequence = [rows.notificationSequence]';
        valid = valid & notification<=labels;
    else
        notification = repmat("",numel(rows),1);
        sequence = zeros(numel(rows),1);
    end
    rows = rows(valid);
    starts = parseTime(labels(valid));
    segmentStart = parseTime(from(valid));
    segmentEnd = parseTime(to(valid));
    w = (starts-segmentStart)./(segmentEnd-segmentStart);
    level = [rows.levelFrom]' + w.*([rows.levelTo]'-[rows.levelFrom]');
    pieces{k} = table(d(valid),period(valid),units(valid),level,notification(valid),sequence(valid), ...
        'VariableNames',{'Date','Period','Unit','Level','Notification','Sequence'});
end
all = vertcat(pieces{:});
assert(~isempty(all),'No valid training period starts after %s.',string(floorDate));
all = sortrows(all,{'Notification','Sequence'},{'descend','descend'});
[~,take] = unique(all(:,{'Date','Period','Unit'}),'rows','stable');
out = all(take,{'Date','Period','Unit','Level'});
end

function time = parseTime(labels)
time = posixtime(datetime(labels,'InputFormat',"yyyy-MM-dd'T'HH:mm:ss'Z'",'TimeZone','UTC'));
end
