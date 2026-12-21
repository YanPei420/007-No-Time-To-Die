function points = loadOperatingPoints(inertiaCsv, demandCsv)
%LOADOPERATINGPOINTS Join NESO inertia and historic demand by settlement key.
% Inertia is NESO's per-period estimate in GVA s; demand is ND in MW.
% Both inputs use settlement dates and periods, avoiding GMT/BST conversion.

I = readtable(inertiaCsv, 'VariableNamingRule', 'preserve');
D = readtable(demandCsv, 'VariableNamingRule', 'preserve');
neededI = {'Settlement Date','Settlement Period','Outturn Inertia'};
neededD = {'SETTLEMENT_DATE','SETTLEMENT_PERIOD','ND'};
assert(all(ismember(neededI, I.Properties.VariableNames)), ...
       'Inertia CSV has unexpected columns.');
assert(all(ismember(neededD, D.Properties.VariableNames)), ...
       'Historic demand CSV has unexpected columns.');

a = table(parseDate(I.('Settlement Date')), ...
          double(I.('Settlement Period')), double(I.('Outturn Inertia')), ...
          'VariableNames', {'date','period','inertiaGVAs'});
b = table(parseDate(D.SETTLEMENT_DATE), ...
          double(D.SETTLEMENT_PERIOD), double(D.ND), ...
          'VariableNames', {'date','period','demandMW'});
points = innerjoin(a, b, 'Keys', {'date','period'});
points = sortrows(points, {'date','period'});
points = rmmissing(points);
points = points(points.inertiaGVAs > 0 & points.demandMW > 0, :);
assert(~isempty(points), 'No matching, positive inertia and demand records.');
end

function d = parseDate(x)
if isdatetime(x)
    d = dateshift(x, 'start', 'day');
else
    d = datetime(string(x), 'InputFormat', 'yyyy-MM-dd');
end
end
