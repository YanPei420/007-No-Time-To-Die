function S = validateFrequency(cfg, outDir)
%VALIDATEFREQUENCY Check the swing-equation solver against the exact solution.
% Uses the lowest-inertia half-hour of S3 on the last case day, read from
% results.mat (run main first), with and without the battery. Run
% separately from main; main does not call this function.
%
%   S = validateFrequency()            % writes to data/frequency_validation
%   S = validateFrequency(cfg, outDir) % other settings or output folder
%
% The swing model is linear, dx/dt = A x + b with x(0) = 0, so it has the
% exact solution x(t) = A^-1 (e^{At} - I) b. swingSim reports the
% eigenvalues of A, the stiffness ratio max|Re(lambda)| / min|Re(lambda)|,
% and the largest frequency error (Hz) of ode45 and ode15s at RelTol 1e-3,
% 1e-6 and 1e-9 with their work counts. This function saves those numbers.

if nargin < 1 || isempty(cfg), cfg = config(); end
here = fileparts(mfilename('fullpath'));
if nargin < 2, outDir = fullfile(here, 'data', 'frequency_validation'); end
if ~isfolder(outDir), mkdir(outDir); end

L = load(fullfile(here, 'results.mat'), 'results');
m3 = L.results(end).M.S3;  fc = L.results(end).fc;
Ht = (cfg.sw.Hnuc * m3.plan.Pn + cfg.sw.Hgas * m3.meanPg) ./ fc.D;   % as in main
[Hmin, tmin] = min(Ht);
lossPU = cfg.sw.lossMW / fc.D(tmin);
runs = {swingSim(Hmin, lossPU, cfg, false), swingSim(Hmin, lossPU, cfg, true)};
names = {'without battery', 'with battery'};

acc = table();  eigT = table();  summary = struct('run', {});
for r = 1:2
    c = runs{r}.check;
    t = [table(repmat(names(r), height(c.solvers), 1), 'VariableNames', {'run'}), c.solvers];
    acc = [acc; t]; %#ok<AGROW>
    lam = c.eigenvalues;
    eigT = [eigT; table(repmat(names(r), numel(lam), 1), real(lam), imag(lam), ...
        -1 ./ real(lam), 'VariableNames', {'run', 'realPerSecond', 'imagPerSecond', ...
        'decayTimeSeconds'})]; %#ok<AGROW>
    summary(r).run = names{r};
    summary(r).inertiaSeconds = runs{r}.H;
    summary(r).lossPU = runs{r}.lossPU;
    summary(r).withBattery = runs{r}.withBattery;
    summary(r).stiffnessRatio = c.stiffnessRatio;
    summary(r).exactNadirHz = c.exactNadir;
    summary(r).modelNadirHz = runs{r}.nadir;
    summary(r).maxErrorHz = max(t.maxFrequencyErrorHz);
end
writetable(acc, fullfile(outDir, 'solver_accuracy.csv'));
writetable(eigT, fullfile(outDir, 'eigenvalues.csv'));
sw = cfg.sw;
settings = struct('caseDate', fc.date, 'period', tmin, 'f0Hz', sw.f0, ...
    'loadDamping', sw.D, 'responseGain', sw.K, 'responseTimeSeconds', sw.Tgov, ...
    'batteryGain', sw.Kb, 'batteryTimeSeconds', sw.Tb, 'lossMW', sw.lossMW, ...
    'durationSeconds', sw.tEnd, 'relTol', [1e-3 1e-6 1e-9], 'absTolOverRelTol', 1e-3, ...
    'errorGridPoints', 3001, 'matlabVersion', version);
writeJSON(fullfile(outDir, 'experiment_settings.json'), settings);
writeJSON(fullfile(outDir, 'validation_summary.json'), summary);

f = figure('Visible', 'off');  hold on;
styles = {'o-', 's--'};  solvers = {'ode45', 'ode15s'};
for r = 1:2
    for k = 1:2
        m = strcmp(acc.run, names{r}) & strcmp(acc.solver, solvers{k});
        plot(acc.functionEvaluations(m), acc.maxFrequencyErrorHz(m), styles{k}, ...
            'DisplayName', sprintf('%s, %s', solvers{k}, names{r}));
    end
end
set(gca, 'XScale', 'log', 'YScale', 'log');  grid on;
xlabel('Function evaluations');  ylabel('Largest frequency error (Hz)');
legend('Location', 'southwest');  title('Swing equation: solver error against the exact solution');
print(f, fullfile(outDir, 'solver_work_precision.png'), '-dpng');  close(f);

S.summary = summary;  S.solvers = acc;  S.eigenvalues = eigT;
fprintf('Frequency validation: stiffness ratio %.2f / %.2f (without / with battery), largest error %.1e Hz.\n', ...
    summary(1).stiffnessRatio, summary(2).stiffnessRatio, max(acc.maxFrequencyErrorHz));
end

function writeJSON(file, value)
fid = fopen(file, 'w');
assert(fid >= 0, 'Cannot open %s.', file);
cleanup = onCleanup(@() fclose(fid));
fprintf(fid, '%s\n', jsonencode(value));
end
