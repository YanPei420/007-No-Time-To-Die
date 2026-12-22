function state = loadElexonBMUDay(dataRoot, date)
%LOADelexonBMUDAY Read historical MEL, PN and metered output by BMU and period.
% Missing/overlapping data are checked before constructing period averages.

arguments
    dataRoot (1,1) string
    date (1,1) string
end
local = datetime(date, 'InputFormat','yyyy-MM-dd', 'TimeZone','Europe/London');
boundaries = local:minutes(30):(local + caldays(1));
assert(numel(boundaries) == 49, 'The replay expects an ordinary 48-period GB day.');
boundaries.TimeZone = 'UTC';
edges = posixtime(boundaries);
root = fullfile(dataRoot, 'gb','raw','elexon');
physical = fullfile(root, 'operations','physical');
roster = readtable(fullfile(physical,'bmu_roster.csv'), 'TextType','string');
temp = tempname;
mkdir(temp);
cleanup = onCleanup(@() rmdir(temp, 's')); %#ok<NASGU>
state = struct('date',date, 'timeUTC',boundaries(1:end-1)', 'roster',roster);
mel = readPhysical(physical, 'mels', date, temp);
pn = readPhysical(physical, 'pn', date, temp);
[state.melMeanMW, state.melStartKnownMW, state.melUpdatedAfterStart] = segments(mel, roster.BMU, edges, true);
[state.pnMeanMW, state.pnStartMW] = segments(pn, roster.BMU, edges, false);
state.meteredMW = metered(root, date, roster.BMU, temp);
end

function rows = readPhysical(folder, dataset, date, temp)
files = dir(fullfile(folder,dataset,'*.json.gz'));
names = string({files.name});
first = extractBefore(names, 11);
last = extractBetween(names, 12, 21);
hits = find(first <= date & date <= last);
assert(~isempty(hits), 'No %s archive covers %s.', dataset, date);
% Prefer the narrowest cache if a shorter date-range request also exists.
lengthDays = days(datetime(last(hits),'InputFormat','yyyy-MM-dd') ...
    - datetime(first(hits),'InputFormat','yyyy-MM-dd'));
[~, shortest] = min(lengthDays);
file = files(hits(shortest));
rows = readGzip(fullfile(file.folder,file.name), temp);
rows = rows(strcmp({rows.settlementDate},date));
end

function [average, atStart, updated] = segments(rows, units, edges, isMEL)
average = nan(numel(units), 48);
atStart = average;
updated = false(size(average));
[found, unit] = ismember(string({rows.bmUnit})',units);
rows = rows(found);
unit = unit(found);
period = [rows.settlementPeriod]';
assert(all(ismember(period,1:48)), 'Unexpected settlement period in physical archive.');
start = timestamps({rows.timeFrom});
stop = timestamps({rows.timeTo});
beginValue = [rows.levelFrom]';
endValue = [rows.levelTo]';
assert(all(isfinite(start) & isfinite(stop) & stop >= start), 'Invalid physical segment timestamps.');
if isMEL
    notice = timestamps({rows.notificationTime});
    sequence = [rows.notificationSequence]';
else
    notice = -inf(size(start));
    sequence = zeros(size(start));
end
key = sub2ind(size(average),unit,period);
[keys, ~, groups] = unique(key);
members = accumarray(groups,(1:numel(key))',[],@(x){x});
for i = 1:numel(keys)
    selected = members{i};
    p = period(selected(1));
    left = edges(p);
    right = edges(p+1);
    selected = selected(start(selected) < right & stop(selected) > left & stop(selected) > start(selected));
    if isempty(selected), continue; end
    if isMEL
        [~, order] = sortrows([notice(selected), sequence(selected)], [1,2], 'descend');
        selected = selected(order);
    end
    coversStart = start(selected) <= left & stop(selected) > left;
    published = (~isMEL | notice(selected) <= left);
    known = selected(coversStart & published);
    if ~isempty(known)
        atStart(keys(i)) = interpolate(known(1), left, start, stop, beginValue, endValue);
    end
    updated(keys(i)) = isMEL && any(notice(selected) > left);
    cuts = unique([left; right; max(left,start(selected)); min(right,stop(selected))]);
    integral = 0;
    isComplete = true;
    for q = 1:numel(cuts)-1
        covering = selected(start(selected) <= cuts(q) & stop(selected) >= cuts(q+1));
        if isempty(covering)
            isComplete = false;
            break
        end
        midpoint = mean(cuts(q:q+1));
        power = interpolate(covering, midpoint, start, stop, beginValue, endValue);
        if ~isMEL && any(abs(power - power(1)) > 1e-6)
            isComplete = false;
            break
        end
        integral = integral + (cuts(q+1)-cuts(q))*power(1);
    end
    if isComplete, average(keys(i)) = integral/(right-left); end
end
end

function value = interpolate(index, t, start, stop, beginValue, endValue)
weight = (t-start(index))./(stop(index)-start(index));
value = beginValue(index) + weight.*(endValue(index)-beginValue(index));
end

function power = metered(root, date, units, temp)
y = extractBefore(date,5);
rows = readGzip(fullfile(root,'b1610',y,date+".json.gz"), temp);
power = nan(numel(units),48);
[found, unit] = ismember(string({rows.bmUnit})',units);
take = found & strcmp({rows.psrType},'Generation')' & strcmp({rows.settlementDate},date)';
rows = rows(take);
period = [rows.settlementPeriod]';
key = sub2ind(size(power),unit(take),period);
quantity = [rows.quantity]';
assert(numel(quantity) == numel(rows), 'Unexpected empty B1610 quantity.');
% Prefer the final reconciliation run if the same BMU-period has revisions.
[~, rank] = ismember(string({rows.settlementRunType})', ["DF","II","SF","R1","R2","R3","RF"]);
[keys, ~, groups] = unique(key);
indices = accumarray(groups,(1:numel(key))',[],@(x){x});
for k = 1:numel(keys)
    same = indices{k};
    best = same(rank(same) == max(rank(same)));
    assert(all(quantity(best) == quantity(best(1))), 'Conflicting B1610 volumes at the same run type.');
    power(keys(k)) = quantity(best(1))*2;  % MWh divided by 0.5 hours.
end
end

function values = timestamps(text)
values = posixtime(datetime(string(text(:)), 'InputFormat',"yyyy-MM-dd'T'HH:mm:ss'Z'", 'TimeZone','UTC'));
end

function data = readGzip(path, folder)
file = gunzip(path,folder);
data = jsondecode(fileread(file{1}));
delete(file{1});
end
