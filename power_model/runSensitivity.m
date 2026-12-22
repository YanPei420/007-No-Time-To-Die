function T = runSensitivity(cfg, outDir, searchSeeds)
%RUNSENSITIVITY Re-optimise S3 and S4 under heavy-tailed forecast errors.
% For each case day, S3 and S4 are selected twice on the SEARCH scenarios
% (cfg.seedSearch): once with Gaussian kicks (B1) and once with Student-t
% kicks (B2). Each selected plan is then evaluated on fresh EVALUATION
% scenarios (cfg.seedEval) under both B1 and B2. Run separately from main;
% main does not call this function.
%
%   T = runSensitivity()                    % writes to data/sensitivity
%   T = runSensitivity(cfg, outDir)         % other settings or output folder
%   T = runSensitivity(cfg, outDir, [1 3])  % repeat for each search seed
%
% Each search seed gives its own files (sensitivity_results_seed<k>.csv,
% paired_differences_seed<k>.csv), so the selected plans can be compared
% across seeds. The evaluation scenarios (cfg.seedEval) are the same for all.
%
% The B1-selected plans are the ones main selects when cfg.noise = 'normal',
% so their B1 rows should match main's S3 and S4 rows.

if nargin < 1 || isempty(cfg), cfg = config(); end
here = fileparts(mfilename('fullpath'));
if nargin < 2 || isempty(outDir), outDir = fullfile(here, 'data', 'sensitivity'); end
if nargin < 3 || isempty(searchSeeds), searchSeeds = cfg.seedSearch; end
assert(~any(searchSeeds == cfg.seedEval), 'Search seeds must differ from cfg.seedEval.');
if ~isfolder(outDir), mkdir(outDir); end

data = loadData(cfg.dataFile);
F = fitAllErrors(data, cfg, cfg.meanMethod);
if isempty(cfg.caseDates)                          % same case days as main
    Nfc = data.D_fc - (data.Wcf_fc * cfg.wind.cap + data.Vcf_fc * cfg.solar.cap);
    [~, iWin] = max(max(data.D_fc, [], 2));
    [~, iSum] = min(min(Nfc, [], 2));
    caseIdx = [iWin iSum];  caseName = {'Winter peak', 'Low net demand'};
else
    caseIdx = arrayfun(@(d) find(data.date == d, 1), cfg.caseDates);
    caseName = arrayfun(@(d) sprintf('%d', d), cfg.caseDates, 'UniformOutput', false);
end

laws = {'normal', 't'};  lawName = {'B1', 'B2'};
strategies = {'S3', 'S4'};
T = table();  runSeconds = zeros(size(searchSeeds));
for seed = searchSeeds
rows = {};  pairs = {};
tic;
for c = 1:numel(caseIdx)
    fc = dayForecast(data, caseIdx(c), cfg);
    fprintf('\n=== %s (%d), search seed %d ===\n', caseName{c}, fc.date, seed);
    for k = 1:2
        % Select under each law on the search scenarios
        th = cell(1, 2);  plan = cell(1, 2);
        for s = 1:2
            scS = genScenarios(fc, F, cfg.Nsearch, seed, laws{s});
            th{s} = strategyTheta(strategies{k}, fc, F, cfg, scS);
            plan{s} = makePlan(fc, th{s}, cfg);
        end
        % Evaluate both plans under each law on the evaluation scenarios
        for e = 1:2
            scE = genScenarios(fc, F, cfg.Neval, cfg.seedEval, laws{e});
            J = zeros(cfg.Neval, 2);
            for s = 1:2
                out = simulateDay(plan{s}, scE, cfg);
                J(:, s) = costOfDay(out, plan{s}, cfg);
                m = metrics(out, J(:, s), cfg);
                rows(end+1, :) = {seed, caseName{c}, fc.date, strategies{k}, lawName{s}, lawName{e}, ...
                    th{s}.R, th{s}.Pb, th{s}.Emax, th{s}.alpha, th{s}.qc, th{s}.qd, ...
                    m.Jmean / 1e3, m.Jci / 1e3, m.LOLP, m.LOLPci, m.EENS, m.EENSci, ...
                    m.Curt, m.Curtci}; %#ok<AGROW>
            end
            % Same evaluation scenarios, so the two plans can be compared in pairs
            r = pairedTest(J(:, 2), J(:, 1));
            pairs(end+1, :) = {seed, caseName{c}, fc.date, strategies{k}, lawName{e}, ...
                r.meanDiff / 1e3, r.ciDiff / 1e3, r.test, r.p}; %#ok<AGROW>
        end
    end
end
runSeconds(searchSeeds == seed) = toc;

Ts = cell2table(rows, 'VariableNames', {'searchSeed', 'caseName', 'date', 'strategy', 'selectedUnder', ...
    'evaluatedUnder', 'reserveMW', 'batteryPowerMW', 'batteryEnergyMWh', 'nuclearMinFraction', ...
    'chargeQuantile', 'dischargeQuantile', 'costMeanKGBP', 'costCI95KGBP', 'LOLP', 'LOLPCI95', ...
    'EENSMWhPerDay', 'EENSCI95', 'curtailmentMWhPerDay', 'curtailmentCI95'});
P = cell2table(pairs, 'VariableNames', {'searchSeed', 'caseName', 'date', 'strategy', 'evaluatedUnder', ...
    'costB2SelectedMinusB1SelectedKGBP', 'CI95KGBP', 'test', 'p'});
writetable(Ts, fullfile(outDir, sprintf('sensitivity_results_seed%d.csv', seed)));
writetable(P, fullfile(outDir, sprintf('paired_differences_seed%d.csv', seed)));
T = [T; Ts]; %#ok<AGROW>
end

settings = struct('caseDates', arrayfun(@(i) data.date(i), caseIdx), ...
    'selectionLaws', {lawName}, 'evaluationLaws', {lawName}, 'searchScenarios', cfg.Nsearch, ...
    'evaluationScenarios', cfg.Neval, 'searchSeeds', searchSeeds, 'seedEval', cfg.seedEval, ...
    'meanMethod', cfg.meanMethod, 'studentTDegreesOfFreedom', [F.D.nu F.W.nu F.V.nu], ...
    'VoLL', cfg.cost.VoLL, 'runSeconds', runSeconds, 'matlabVersion', version);
writeJSON(fullfile(outDir, 'experiment_settings.json'), settings);

fprintf('\n%4s %-15s %-3s %-4s %-4s | %6s %6s %6s %5s | %15s %17s %9s %9s\n', 'Seed', 'Case', 'Str', ...
    'Sel', 'Eval', 'R', 'Pb', 'Emax', 'alpha', 'cost (kGBP)', 'LOLP', 'EENS', 'Curt');
for i = 1:height(T)
    fprintf('%4d %-15s %-3s %-4s %-4s | %6.0f %6.0f %6.0f %5.2f | %7.0f +/- %4.0f %7.4f +/- %.4f %9.1f %9.0f\n', ...
        T.searchSeed(i), T.caseName{i}, T.strategy{i}, T.selectedUnder{i}, T.evaluatedUnder{i}, T.reserveMW(i), ...
        T.batteryPowerMW(i), T.batteryEnergyMWh(i), T.nuclearMinFraction(i), T.costMeanKGBP(i), ...
        T.costCI95KGBP(i), T.LOLP(i), T.LOLPCI95(i), T.EENSMWhPerDay(i), T.curtailmentMWhPerDay(i));
end
fprintf('Sensitivity run took %.0f s; results in %s\n', sum(runSeconds), outDir);
end

function writeJSON(file, value)
fid = fopen(file, 'w');
assert(fid >= 0, 'Cannot open %s.', file);
cleanup = onCleanup(@() fclose(fid));
fprintf(fid, '%s\n', jsonencode(value));
end
