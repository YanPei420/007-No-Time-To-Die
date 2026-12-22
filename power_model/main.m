%% MAIN  Balancing cost and reliability in a low-carbon power system.
%
% Runs the whole project, top to bottom:
%   1. load and clean data            5. compare strategies S1-S4 (+ paired tests)
%   2. fit OU error models + checks   6. VoLL sensitivity sweep
%   3. pick the case-study days       7. Monte Carlo convergence check
%   4. scenarios (search + eval)      8. extensions: gas-ODE check, xenon, swing
%
% VIEWPOINT: system operator minimising total production cost (config.m).
% Figures go to ./figures, numbers to results.mat.
%
% Before the real data is ready, the script runs on SYNTHETIC test data
% (makeSyntheticData.m). Never report those numbers.

clear; close all; clc;
cfg = config();
figDir = fullfile(pwd, 'figures');            % full path: exist('figures','dir') can be
if ~isfolder(figDir), mkdir(figDir); end      % fooled by a 'figures' folder elsewhere on the path
set(0, 'DefaultFigureVisible', 'off');     % figures are saved, not shown

%% 1. Data
if exist(cfg.dataFile, 'file')
    data = loadData(cfg.dataFile);
    synthetic = false;
else
    warning('%s not found - using SYNTHETIC test data. Run prepareNESO first.', cfg.dataFile);
    makeSyntheticData('gb_data_synthetic.csv');
    data = loadData('gb_data_synthetic.csv');
    synthetic = true;
end

%% 2. Fit the OU error models (statistics)
F = fitAllErrors(data, cfg, cfg.meanMethod);
fprintf('OU mean estimator: %s\n', cfg.meanMethod);
src = {'Demand', 'Wind', 'Solar'};  fits = {F.D, F.W, F.V};
fprintf('\n=== OU / AR(1) fits (MW of the modelled system) ===\n');
fprintf('%-7s %7s %8s %9s %9s %9s %8s %8s %6s\n', 'Source', 'a', 'b', 'mu', 'lambda/h', 'sigma', 'KS p', 'ex.kurt', 'nu');
for i = 1:3
    f = fits{i};
    [~, pks] = ksNormal(f.xi(~isnan(f.xi)));
    fits{i}.pKS = pks;
    fprintf('%-7s %7.3f %8.1f %9.1f %9.3f %9.1f %8.3f %8.2f %6.1f\n', src{i}, f.a, f.b, f.mu, f.lambda, f.sigma, pks, f.kurt, f.nu);
end
fprintf('(solar b, mu, sigma are per unit of g(t), i.e. at the midday peak)\n');
fprintf('Scenario kicks: %s (nu = Student-t degrees of freedom matching the excess kurtosis)\n', cfg.noise);
fprintf('Residual correlation [D W V]:\n'); disp(round(F.Sigma * 1000) / 1000);

figure; for i = 1:3
    subplot(1, 3, i);
    xi = sort(fits{i}.xi(~isnan(fits{i}.xi)));
    p = ((1:numel(xi))' - 0.5) / numel(xi);
    zq = sqrt(2) * erfinv(2 * p - 1);                % normal quantiles
    plot(zq, xi, '.', zq, zq, 'k-'); grid on;
    title(sprintf('%s residuals', src{i})); xlabel('Normal quantile'); ylabel('Residual quantile');
end
print(fullfile(figDir, 'qq_residuals.png'), '-dpng');

%% 3. Case-study days
if isempty(cfg.caseDates)
    Nfc = data.D_fc - (data.Wcf_fc * cfg.wind.cap + data.Vcf_fc * cfg.solar.cap);
    [~, iWin] = max(max(data.D_fc, [], 2));          % highest forecast peak demand
    [~, iSum] = min(min(Nfc, [], 2));                % lowest forecast net demand (most surplus)
    caseIdx = [iWin iSum];  caseName = {'Winter peak', 'Low net demand'};
else
    caseIdx = arrayfun(@(d) find(data.date == d, 1), cfg.caseDates);
    caseName = arrayfun(@(d) sprintf('%d', d), cfg.caseDates, 'UniformOutput', false);
end

strategies = {'S1', 'S2', 'S3', 'S4'};
results = struct();
nOver = 0;  nTried = 0;  overMax = 0;           % surplus beyond wind + solar (reported once, below)
for c = 1:numel(caseIdx)
    fc = dayForecast(data, caseIdx(c), cfg);
    fprintf('\n=== Case %d: %s (%d) ===\n', c, caseName{c}, fc.date);

    %% 4. Scenarios: one set to search, a fresh set to evaluate
    scS = genScenarios(fc, F, cfg.Nsearch, cfg.seedSearch, cfg.noise);
    scE = genScenarios(fc, F, cfg.Neval,   cfg.seedEval,   cfg.noise);

    %% 5. Strategies
    M = struct();  J = zeros(cfg.Neval, 4);
    tried = zeros(0, 10);                       % search candidates for this day
    for k = 1:4
        [th, tr] = strategyTheta(strategies{k}, fc, F, cfg, scS);
        tried = [tried; tr]; %#ok<AGROW>
        plan = makePlan(fc, th, cfg);
        out  = simulateDay(plan, scE, cfg);
        overMax = max(overMax, max(out.over(:)));
        J(:, k) = costOfDay(out, plan, cfg);
        m = metrics(out, J(:, k), cfg);
        m.theta = th;  m.plan = plan;  m.meanB = mean(out.B);  m.meanPg = mean(out.Pg);
        M.(strategies{k}) = m;
    end

    % S4 repeats the S3 candidates, so count each different plan once
    cand = unique(tried(:, [1:6 10]), 'rows');
    nTried = nTried + size(cand, 1);  nOver = nOver + sum(cand(:, 7));

    fprintf('%-4s %8s %6s %7s %5s %4s | %16s %19s %18s %18s %16s\n', 'Str', 'R(MW)', 'Pb', 'Emax', ...
        'alpha', 'q', 'cost (kGBP)', 'LOLP', 'EENS (MWh/d)', 'Surplus (MWh/d)', 'Curt (MWh/d)');
    for k = 1:4
        m = M.(strategies{k});  th = m.theta;
        fprintf('%-4s %8.0f %6.0f %7.0f %5.2f %4.2f | %7.0f +/- %4.0f %8.4f +/- %.4f %8.0f +/- %5.0f %8.2f +/- %5.2f %7.0f +/- %4.0f\n', ...
            strategies{k}, th.R, th.Pb, th.Emax, th.alpha, th.qc, m.Jmean / 1e3, m.Jci / 1e3, ...
            m.LOLP, m.LOLPci, m.EENS, m.EENSci, m.Surplus, m.SurplusCI, m.Curt, m.Curtci);
    end

    fprintf('Paired comparisons against S1 (same %d scenarios):\n', cfg.Neval);
    for k = 2:4
        r = pairedTest(J(:, k), J(:, 1));
        fprintf('  %s - S1: %+8.0f +/- %6.0f GBP/day, %s p = %.2g\n', ...
            strategies{k}, r.meanDiff, r.ciDiff, r.test, r.p);
        M.(strategies{k}).vsS1 = r;
    end
    r = pairedTest(J(:, 4), J(:, 3));
    fprintf('  S4 - S3: %+8.0f +/- %6.0f GBP/day, %s p = %.2g\n', r.meanDiff, r.ciDiff, r.test, r.p);
    M.S4.vsS3 = r;

    % Heavy tails: run the same final plans on scenarios with the other kind of
    % kick (same seed, so the same underlying random numbers). A normal model
    % that understates extreme errors shows up here as lower LOLP and EENS.
    if strcmp(cfg.noise, 't'), other = 'normal'; else, other = 't'; end
    scO = genScenarios(fc, F, cfg.Neval, cfg.seedEval, other);
    fprintf('Same plans, %s kicks vs %s kicks:\n', cfg.noise, other);
    fprintf('%-4s | %21s | %21s | %21s\n', 'Str', 'cost kGBP (main/other)', 'LOLP (main/other)', 'EENS MWh/d (main/other)');
    noiseCmp = zeros(4, 6);
    for k = 1:4
        m = M.(strategies{k});
        outO = simulateDay(m.plan, scO, cfg);
        mO = metrics(outO, costOfDay(outO, m.plan, cfg), cfg);
        noiseCmp(k, :) = [m.Jmean mO.Jmean m.LOLP mO.LOLP m.EENS mO.EENS];
        fprintf('%-4s | %9.0f / %9.0f | %9.4f / %9.4f | %9.0f / %9.0f\n', strategies{k}, ...
            m.Jmean / 1e3, mO.Jmean / 1e3, m.LOLP, mO.LOLP, m.EENS, mO.EENS);
    end
    M.noiseCompare = noiseCmp;  M.noiseOther = other;

    % Figure: forecast and the S3 plan
    p3 = M.S3.plan;  hrs = (1:cfg.T) * cfg.dt;
    figure; plot(hrs, fc.D, 'k', hrs, fc.W, 'b'); hold on;
    plot(hrs, fc.V, 'Color', [0.9 0.6 0]);      % own call: 'Color' applies to every line in a call
    plot(hrs, fc.N, 'k--', hrs, p3.Pn, 'm', hrs, p3.G, 'r', hrs, p3.Bhat, 'g');
    legend('Demand', 'Wind', 'Solar', 'Net demand', 'Nuclear', 'Gas plan', 'Battery plan', 'Location', 'eastoutside');
    xlabel('Hour'); ylabel('MW'); title(sprintf('%s: forecast and S3 plan', caseName{c})); grid on;
    print(fullfile(figDir, sprintf('case%d_plan.png', c)), '-dpng');

    % Figure: cost distributions
    figure; hold on;
    edges = linspace(min(J(:)), myQuantile(J(:), 0.99), 40);
    for k = 1:4, hc = histc(J(:, k), edges); plot(edges / 1e3, hc, 'LineWidth', 1.5); end
    legend(strategies); xlabel('Daily cost (kGBP)'); ylabel('Scenarios'); grid on;
    title(sprintf('%s: cost distribution by strategy', caseName{c}));
    print(fullfile(figDir, sprintf('case%d_costs.png', c)), '-dpng');

    %% 6. VoLL sensitivity: does the ranking change with the value of lost load?
    fprintf('VoLL sensitivity (mean cost kGBP/day; best strategy; its R):\n');
    sweep = zeros(numel(cfg.VoLLsweep), 4);
    for v = 1:numel(cfg.VoLLsweep)
        VoLL = cfg.VoLLsweep(v);
        for k = 1:4
            th   = strategyTheta(strategies{k}, fc, F, cfg, scS, VoLL);
            plan = makePlan(fc, th, cfg);
            out  = simulateDay(plan, scE, cfg);
            overMax = max(overMax, max(out.over(:)));
            sweep(v, k) = mean(costOfDay(out, plan, cfg, VoLL));
            Rv(k) = th.R; %#ok<SAGROW>
        end
        [~, kb] = min(sweep(v, :));
        fprintf('  VoLL %6d: S1 %7.0f  S2 %7.0f  S3 %7.0f  S4 %7.0f  -> best %s (R = %.0f MW)\n', ...
            VoLL, sweep(v, :) / 1e3, strategies{kb}, Rv(kb));
    end
    M.VoLLsweep = sweep;
    figure; plot(cfg.VoLLsweep, sweep / 1e3, 'o-', 'LineWidth', 1.5); grid on;
    legend(strategies); xlabel('VoLL (GBP/MWh)'); ylabel('Mean daily cost (kGBP)');
    title(sprintf('%s: VoLL sensitivity', caseName{c}));
    print(fullfile(figDir, sprintf('case%d_voll.png', c)), '-dpng');

    %% 7. Monte Carlo convergence: CI half-width of S3 cost vs N
    Ns = round(logspace(1, log10(cfg.Neval), 15));
    hw = arrayfun(@(n) 1.96 * std(J(1:n, 3)) / sqrt(n), Ns);
    figure; loglog(Ns, hw / 1e3, 'o-', Ns, hw(end) / 1e3 * sqrt(Ns(end) ./ Ns), 'k--'); grid on;
    legend('95% CI half-width', '1/sqrt(N) reference'); xlabel('Scenarios N'); ylabel('kGBP');
    title(sprintf('%s: Monte Carlo convergence (S3 cost)', caseName{c}));
    print(fullfile(figDir, sprintf('case%d_convergence.png', c)), '-dpng');

    results(c).name = caseName{c};  results(c).date = fc.date;
    results(c).M = M;  results(c).J = J;  results(c).fc = fc;
end

%% One summary warning instead of one per simulateDay call
if overMax > cfg.overTol
    warning('main:overgen', 'Surplus exceeded wind and solar by up to %.0f MW in the final plans.', overMax);
elseif nOver > 0
    warning('main:overgen', ['In some search candidates gas could not ramp down fast enough, so surplus ' ...
        'exceeded wind and solar by more than %.0f MW. Final plans stay within that (largest %.0f MW).'], ...
        cfg.overTol, overMax);
end
fprintf('Search candidates affected: %d of %d.\n', nOver, nTried);

%% 8a. Check the exact gas-lag solution against ode45
v = validateGasODE(cfg);
fprintf('\nGas lag ODE check: exact avg %.3f vs ode45 %.3f MW (max error %.2g)\n', ...
    v.exactAvg, v.odeAvg, v.maxErr);

%% 8b. Extension A: xenon demo (cut nuclear at midday, then try to return to full power)
alphaX = min(cfg.grid.alpha);  hrs = (1:cfg.T) * cfg.dt;
target = ones(1, cfg.T);  target(hrs > 10 & hrs <= 17) = alphaX;   % low 10:00-17:00
Pdemo = cfg.nuc.Pcap * ones(1, cfg.T);
for t = 2:cfg.T                                                    % same ramp limit as S4
    Pdemo(t) = cfg.nuc.Pcap * clamp(target(t), Pdemo(t-1) / cfg.nuc.Pcap - cfg.nuc.ramp, ...
                                               Pdemo(t-1) / cfg.nuc.Pcap + cfg.nuc.ramp);
end
[Pxe, Xx, Ix] = xenonLimit(Pdemo, cfg);
figure; subplot(2, 1, 1);
plot(hrs, Pdemo, 'b', hrs, Pxe, 'r--', 'LineWidth', 1.2); grid on; ylabel('Nuclear (MW)');
ylim([0.95 * alphaX 1.05] * cfg.nuc.Pcap);  xlim([0 24]);
legend('Ramp limit only', 'With xenon limit', 'Location', 'southwest');
title('Extension A: xenon delays the return to full power after a midday cut');
subplot(2, 1, 2); plot((0:cfg.T) * cfg.dt, Xx, 'r', (0:cfg.T) * cfg.dt, Ix, 'k'); grid on;
xlim([0 24]);  legend('Xenon X', 'Iodine I', 'Location', 'southwest'); xlabel('Hour'); ylabel('Fraction of equilibrium');
print(fullfile(figDir, 'xenon.png'), '-dpng');
fprintf('Xenon demo (nuclear cut to %.0f%% from 10:00 to 17:00): peak X = %.2f, energy lost to xenon = %.0f MWh\n', ...
    100 * alphaX, max(Xx), sum(Pdemo - Pxe) * cfg.dt);

%% 8c. Extension B: swing equation at the lowest-inertia half-hour (S3, case 2)
% Inertia from spinning plants only (wind and solar add almost none):
%   H_t = (Hnuc Pn + Hgas Pg) / D
m3 = results(end).M.S3;
Ht = (cfg.sw.Hnuc * m3.plan.Pn + cfg.sw.Hgas * m3.meanPg) ./ results(end).fc.D;
[Hmin, tmin] = min(Ht);
lossPU = cfg.sw.lossMW / results(end).fc.D(tmin);
s0 = swingSim(Hmin, lossPU, cfg, false);
s1 = swingSim(Hmin, lossPU, cfg, true);
fprintf('\nSwing equation at the lowest-inertia half-hour (period %d, H = %.2f s, loss = %.3f pu):\n', ...
    tmin, Hmin, lossPU);
fprintf('  RoCoF %.2f Hz/s | nadir %.2f Hz without battery, %.2f Hz with battery | settles %.2f Hz\n', ...
    s0.RoCoF, s0.nadir, s1.nadir, s0.fss);
chk = s1.check;
fprintf('  Solver check (with battery): eigenvalues %s 1/s, stiffness ratio %.2f\n', ...
    mat2str(chk.eigenvalues.', 3), chk.stiffnessRatio);
for k = 1:height(chk.solvers)
    fprintf('    %-6s RelTol %.0e: largest error %.1e Hz, %d function evaluations\n', ...
        chk.solvers.solver{k}, chk.solvers.relTol(k), chk.solvers.maxFrequencyErrorHz(k), ...
        chk.solvers.functionEvaluations(k));
end
fprintf('  (validateFrequency saves these numbers to data/frequency_validation/)\n');
Href = [6 4 2];
figure; hold on;
for h = Href, s = swingSim(h, 0.05, cfg, false); plot(s.t, s.f); end
plot(s1.t, s1.f, 'k', 'LineWidth', 1.5);
yline_ = @(y) plot([0 cfg.sw.tEnd], [y y], 'k:');  yline_(49.5);
legend('H = 6 s', 'H = 4 s', 'H = 2 s', sprintf('Case 2, H = %.1f s, with battery', Hmin), '49.5 Hz limit');
xlabel('Seconds after the trip'); ylabel('Frequency (Hz)'); grid on;
title('Extension B: frequency after a sudden loss');
print(fullfile(figDir, 'swing.png'), '-dpng');

save('results.mat', 'results', 'F', 'cfg', 'synthetic');
if synthetic, fprintf('\n*** These results come from SYNTHETIC test data. Do not report them. ***\n'); end
