function S = validateDispatch(cfg, outDir)
%VALIDATEDISPATCH Controlled physical checks of the real-time dispatch.
% Runs simulateDay and costOfDay on small hand-built plans whose correct
% behaviour is known in closed form. No NESO data and no random numbers
% are used, so the results are exactly reproducible. Run separately from
% main; main does not call this function.
%
%   S = validateDispatch()            % writes to data/dispatch_validation
%   S = validateDispatch(cfg, outDir) % other settings or output folder
%
% Every experiment is checked against
%   (1) power balance  D = Pn + Pg + W + V + B + S - C - over
%   (2) battery energy E(t+1) = E(t) - dt (B+/etaD + etaC B-)
%   (3) physical limits Emin <= E <= Emax, |B| <= Pb, Gmin <= Pg <= Gmax,
%       Pg <= G + R, C <= W + V, S >= 0, C >= 0, over >= 0
% and against the expected values listed for that experiment.

if nargin < 1 || isempty(cfg), cfg = config(); end
if nargin < 2
    outDir = fullfile(fileparts(mfilename('fullpath')), 'data', 'dispatch_validation');
end
if ~isfolder(outDir), mkdir(outDir); end
assert(cfg.T == 48 && cfg.dt == 0.5, 'Expected 48 half-hours.');

T = cfg.T;  dt = cfg.dt;  b = cfg.batt;  tau = cfg.gas.tau;
lagE = exp(-dt / tau);  lagA = (tau / dt) * (1 - lagE);
tol.powerMW   = 1e-6;   % identity up to rounding of sums of ~1e4 MW numbers
tol.energyMWh = 1e-6;   % same recursion as simulateDay, rounding only
tol.closedMW  = 1e-6;   % closed-form lag solution, rounding only
tol.odeMW     = 1e-3;   % ode45 at RelTol = AbsTol = 1e-8 on a 1000 MW step
tol.costRel   = 1e-9;   % relative, sums of ~1e7 GBP

C = cell(0, 8);    % experiment, check, unit, expected, simulated, absErr, tol, pass
I = cell(0, 11);   % invariant residuals per experiment
k = (0:T-1);       % periods since a step at t = 1
stepAvg = 1 - lagA * lagE .^ k;    % average gas response to a unit step, period k

%% E1 Zero forecast error: the simulation must reproduce the plan exactly
fc.N = 18000 + 6000 * sin(2 * pi * ((1:T) - 12) / T);
th = struct('R', 2000, 'Pb', 2000, 'Emax', 8000, 'qc', 0.25, 'qd', 0.75, 'alpha', 1);
plan = makePlan(fc, th, cfg);
sc = scen(fc.N, T);
out = simulateDay(plan, sc, cfg);
[C, I] = invariants(C, I, 'E1 zero error', plan, sc, out, cfg, tol);
C = check(C, 'E1 zero error', 'max |Pg - G|', 'MW', 0, max(abs(out.Pg - plan.G)), tol.powerMW);
C = check(C, 'E1 zero error', 'max |B - Bhat|', 'MW', 0, max(abs(out.B - plan.Bhat)), tol.powerMW);
C = check(C, 'E1 zero error', 'max |E - Ehat|', 'MWh', 0, max(abs(out.E - plan.Ehat)), tol.energyMWh);
C = check(C, 'E1 zero error', 'unserved energy', 'MWh', 0, sum(out.S) * dt, tol.energyMWh);

%% E2 Gas step up, no battery: exact first-order lag
G0 = 10000;  du = 1000;
plan = flatPlan(cfg, G0, 4000, 0, 0, 0, 0.5);
sc = scen(plan.Pn + plan.G + du, T);
out = simulateDay(plan, sc, cfg);
v = validateGasODE(cfg);
[C, I] = invariants(C, I, 'E2 gas step up', plan, sc, out, cfg, tol);
C = check(C, 'E2 gas step up', 'max |Pg - closed form|', 'MW', 0, max(abs(out.Pg - (G0 + du * stepAvg))), tol.closedMW);
C = check(C, 'E2 gas step up', 'first-period average vs ode45', 'MW', v.odeAvg, out.Pg(1) - G0, tol.odeMW);
C = check(C, 'E2 gas step up', 'unserved energy = lag deficit', 'MWh', du * lagA * sum(lagE .^ k) * dt, sum(out.S) * dt, tol.energyMWh);
stepTable = table((1:T)', out.Pg', (G0 + du * stepAvg)', out.S', ...
    'VariableNames', {'period', 'gasSimulatedMW', 'gasClosedFormMW', 'unservedMW'});

%% E3 Gas step down, no battery: surplus is curtailed while gas falls
plan = flatPlan(cfg, G0, 4000, 0, 0, 0, 0.5);
sc = scen(plan.Pn + plan.G - du, T);
out = simulateDay(plan, sc, cfg);
[C, I] = invariants(C, I, 'E3 gas step down', plan, sc, out, cfg, tol);
C = check(C, 'E3 gas step down', 'max |Pg - closed form|', 'MW', 0, max(abs(out.Pg - (G0 - du * stepAvg))), tol.closedMW);
C = check(C, 'E3 gas step down', 'curtailed energy = lag surplus', 'MWh', du * lagA * sum(lagE .^ k) * dt, sum(out.C) * dt, tol.energyMWh);

%% E4 Step larger than reserve: gas stops at G + R, the rest is unserved
R = 2000;  big = 3000;
plan = flatPlan(cfg, G0, R, 0, 0, 0, 0.5);
sc = scen(plan.Pn + plan.G + big, T);
out = simulateDay(plan, sc, cfg);
[C, I] = invariants(C, I, 'E4 reserve limit', plan, sc, out, cfg, tol);
C = check(C, 'E4 reserve limit', 'max |Pg - (G + R step)|', 'MW', 0, max(abs(out.Pg - (G0 + R * stepAvg))), tol.closedMW);
C = check(C, 'E4 reserve limit', 'final-period unserved', 'MW', big - R * stepAvg(end), out.S(end), tol.closedMW);

%% E5 Surplus larger than gas can absorb: gas stops at Gmin, the rest is curtailed
Glow = 500;
plan = flatPlan(cfg, Glow, 0, 0, 0, 0, 0.5);
sc = scen(plan.Pn + plan.G - 2000, T);
out = simulateDay(plan, sc, cfg);
[C, I] = invariants(C, I, 'E5 gas floor', plan, sc, out, cfg, tol);
C = check(C, 'E5 gas floor', 'max |Pg - (G - (G-Gmin) step)|', 'MW', 0, ...
    max(abs(out.Pg - (Glow - (Glow - cfg.gas.Gmin) * stepAvg))), tol.closedMW);
C = check(C, 'E5 gas floor', 'final-period curtailment', 'MW', 2000 - (Glow - cfg.gas.Gmin) * stepAvg(end), out.C(end), tol.closedMW);

%% E6 Battery covers the gas lag, then the terminal refill is charged
Emax = 10000;
plan = flatPlan(cfg, G0, 4000, 3000, Emax, 0, 0.5);
sc = scen(plan.Pn + plan.G + du, T);
out = simulateDay(plan, sc, cfg);
[C, I] = invariants(C, I, 'E6 battery covers lag', plan, sc, out, cfg, tol);
Bexp = du * (1 - stepAvg);                       % what gas has not yet delivered
C = check(C, 'E6 battery covers lag', 'unserved energy', 'MWh', 0, sum(out.S) * dt, tol.energyMWh);
C = check(C, 'E6 battery covers lag', 'max |B - lag deficit|', 'MW', 0, max(abs(out.B - Bexp)), tol.closedMW);
C = check(C, 'E6 battery covers lag', 'energy drawn = dt sum(B)/etaD', 'MWh', dt * sum(Bexp) / b.etaD, plan.E0 - out.E(end), tol.energyMWh);
J = costOfDay(out, plan, cfg);
outFull = out;  outFull.E(:, end) = plan.E0;     % same day, battery handed back full
refill = (plan.E0 - out.E(end)) / b.etaC * cfg.cost.refill;
C = check(C, 'E6 battery covers lag', 'terminal refill cost', 'GBP', refill, J - costOfDay(outFull, plan, cfg), tol.costRel * J);
C = check(C, 'E6 battery covers lag', 'total cost from components', 'GBP', manualCost(out, plan, cfg), J, tol.costRel * J);
lagTable = table((1:T)', out.Pg', out.B', out.E(1:T)', out.S', ...
    'VariableNames', {'period', 'gasMW', 'batteryMW', 'stateOfChargeStartMWh', 'unservedMW'});

%% E7 Battery empty but plan says discharge: gas must take over within R
Bplan = 1000;
plan = flatPlan(cfg, G0, 3000, 2000, 8000, Bplan, b.Emin);   % starts at Emin
sc = scen(plan.Pn + plan.G + plan.Bhat, T);
out = simulateDay(plan, sc, cfg);
[C, I] = invariants(C, I, 'E7 empty battery', plan, sc, out, cfg, tol);
C = check(C, 'E7 empty battery', 'max |Pg - (G + Bhat step)|', 'MW', 0, max(abs(out.Pg - (G0 + Bplan * stepAvg))), tol.closedMW);
C = check(C, 'E7 empty battery', 'unserved energy = lag deficit', 'MWh', Bplan * lagA * sum(lagE .^ k) * dt, sum(out.S) * dt, tol.energyMWh);
emptyTable = table((1:T)', plan.Bhat', out.B', plan.G', out.Pg', out.S', out.E(1:T)', ...
    'VariableNames', {'period', 'plannedBatteryMW', 'batteryMW', 'plannedGasMW', 'gasMW', ...
    'unservedMW', 'stateOfChargeStartMWh'});

%% E8 Battery full but plan says charge: gas must back off
plan = flatPlan(cfg, G0, 0, 2000, 8000, -Bplan, 1);           % starts at Emax
sc = scen(plan.Pn + plan.G + plan.Bhat, T);
out = simulateDay(plan, sc, cfg);
[C, I] = invariants(C, I, 'E8 full battery', plan, sc, out, cfg, tol);
C = check(C, 'E8 full battery', 'max |Pg - (G - |Bhat| step)|', 'MW', 0, max(abs(out.Pg - (G0 - Bplan * stepAvg))), tol.closedMW);
C = check(C, 'E8 full battery', 'curtailed energy = lag surplus', 'MWh', Bplan * lagA * sum(lagE .^ k) * dt, sum(out.C) * dt, tol.energyMWh);

%% E9 Settlement boundary: plan jumps while a correction is carried
% A 5000 MW downward correction is still decaying when the plan drops to
% Gmin; without the boundary projection actual gas would start below Gmin.
plan = flatPlan(cfg, 20000, 1000, 0, 0, 0, 0.5);
plan.G(25:T) = cfg.gas.Gmin;
sc = scen(plan.Pn + plan.G + [-5000 * ones(1, 24), zeros(1, 24)], T);
out = simulateDay(plan, sc, cfg);
[C, I] = invariants(C, I, 'E9 boundary', plan, sc, out, cfg, tol);

%% E10 Battery at a limit while a gas correction is still settling
% The battery is empty and the plan says discharge 1000 MW, so gas covers
% the plan. For 24 half-hours demand is 2000 MW above that, so gas rises by
% 3000 MW. When the extra demand ends, gas falls back with a lag and its
% excess must charge the empty battery instead of being curtailed.
Bplan = 1000;  extra = 2000;
plan = flatPlan(cfg, G0, 3000, 2000, 8000, Bplan, b.Emin);   % starts at Emin
sc = scen(plan.Pn + plan.G + plan.Bhat + [extra * ones(1, 24), zeros(1, 24)], T);
out = simulateDay(plan, sc, cfg);
[C, I] = invariants(C, I, 'E10 settling into limit', plan, sc, out, cfg, tol);
dg25 = (Bplan + extra) * (1 - lagE ^ 24);        % gas correction carried into period 25
C = check(C, 'E10 settling into limit', 'period-25 battery = -(gas excess)', 'MW', ...
    -(dg25 - Bplan) * lagA, out.B(25), tol.closedMW);
C = check(C, 'E10 settling into limit', 'curtailed energy', 'MWh', 0, sum(out.C) * dt, tol.energyMWh);

%% Save
Ct = cell2table(C, 'VariableNames', {'experiment', 'check', 'unit', 'expected', ...
    'simulated', 'absError', 'tolerance', 'pass'});
It = cell2table(I, 'VariableNames', {'experiment', 'powerBalanceMW', 'energyRecursionMWh', ...
    'belowEminMWh', 'aboveEmaxMWh', 'batteryOverPbMW', 'gasBelowGminMW', 'gasAboveGmaxMW', ...
    'gasAboveReserveMW', 'curtailmentOverRenewablesMW', 'simultaneousShortSurplus'});
writetable(Ct, fullfile(outDir, 'experiment_checks.csv'));
writetable(It, fullfile(outDir, 'invariant_residuals.csv'));
writetable(stepTable, fullfile(outDir, 'gas_step_response.csv'));
writetable(lagTable, fullfile(outDir, 'battery_covers_gas_lag.csv'));
writetable(emptyTable, fullfile(outDir, 'empty_battery_response.csv'));
settings = struct('tauHours', tau, 'dtHours', dt, 'periods', T, 'etaC', b.etaC, ...
    'etaD', b.etaD, 'EminFraction', b.Emin, 'GminMW', cfg.gas.Gmin, 'GmaxMW', cfg.gas.Gmax, ...
    'nuclearMW', cfg.nuc.Pcap, 'tolerances', tol, 'randomNumbers', 'none', ...
    'matlabVersion', version);
writeJSON(fullfile(outDir, 'experiment_settings.json'), settings);
S.checks = Ct;  S.invariants = It;
S.nChecks = height(Ct);  S.nFailed = sum(~Ct.pass);
S.failed = Ct.check(~Ct.pass);  S.failedExperiments = unique(Ct.experiment(~Ct.pass));
writeJSON(fullfile(outDir, 'validation_summary.json'), rmfield(S, {'checks', 'invariants'}));
plotFigures(outDir, stepTable, lagTable, emptyTable);
fprintf('Dispatch validation: %d of %d checks passed.\n', S.nChecks - S.nFailed, S.nChecks);
for i = find(~Ct.pass)'
    fprintf('  FAIL %-24s %-36s expected %.6g, got %.6g\n', Ct.experiment{i}, Ct.check{i}, ...
        Ct.expected(i), Ct.simulated(i));
end
end

function plan = flatPlan(cfg, G, R, Pb, Emax, Bhat, E0frac)
% Constant plan: nuclear at capacity, gas G, reserve R, battery Pb/Emax.
T = cfg.T;
plan.Pn = cfg.nuc.Pcap * ones(1, T);  plan.G = G * ones(1, T);
plan.Bhat = Bhat * ones(1, T);  plan.R = R;  plan.Pb = Pb;
plan.Emax = Emax;  plan.Emin = cfg.batt.Emin * Emax;  plan.E0 = E0frac * Emax;
end

function sc = scen(N, T)
% One scenario with fixed wind and solar, so that D = N + W + V.
sc.W = 8000 * ones(1, T);  sc.V = 2000 * ones(1, T);
sc.N = N;  sc.D = N + sc.W + sc.V;
end

function C = check(C, experiment, name, unit, expected, simulated, tolerance)
err = abs(simulated - expected);
C(end+1, :) = {experiment, name, unit, expected, simulated, err, tolerance, err <= tolerance};
end

function [C, I] = invariants(C, I, experiment, plan, sc, out, cfg, tol)
b = cfg.batt;  dt = cfg.dt;  B = out.B;
balance = sc.D - (plan.Pn + out.Pg + sc.W + sc.V + B) - (out.S - out.C - out.over);
dE = -dt * ((B >= 0) .* B / b.etaD + (B < 0) .* B * b.etaC);
r = [max(abs(balance(:))), ...
     max(abs(diff(out.E, 1, 2) - dE), [], 'all'), ...
     max([0, plan.Emin - min(out.E(:))]), max([0, max(out.E(:)) - plan.Emax]), ...
     max([0, max(abs(B(:))) - plan.Pb]), ...
     max([0, cfg.gas.Gmin - min(out.Pg(:))]), max([0, max(out.Pg(:)) - cfg.gas.Gmax]), ...
     max([0, max(out.Pg - plan.G - plan.R, [], 'all')]), ...
     max([0, max(out.C - sc.W - sc.V, [], 'all')]), ...
     sum(out.S(:) > 0 & (out.C(:) + out.over(:)) > 0)];
I(end+1, :) = [{experiment}, num2cell(r)];
lim = [tol.powerMW, tol.energyMWh, tol.energyMWh, tol.energyMWh, tol.powerMW, ...
       tol.powerMW, tol.powerMW, tol.powerMW, tol.powerMW, 0];
names = {'power balance', 'battery energy recursion', 'state of charge >= Emin', ...
         'state of charge <= Emax', '|B| <= Pb', 'Pg >= Gmin', 'Pg <= Gmax', 'Pg <= G + R', ...
         'C <= W + V', 'no shortfall and surplus together'};
units = {'MW', 'MWh', 'MWh', 'MWh', 'MW', 'MW', 'MW', 'MW', 'MW', 'periods'};
for i = 1:numel(r)
    C = check(C, experiment, names{i}, units{i}, 0, r(i), lim(i));
end
end

function J = manualCost(out, plan, cfg)
% Independent restatement of the cost in doc section 6, term by term.
c = cfg.cost;  dt = cfg.dt;  T = numel(plan.Pn);
peak = false(1, T);  peak(c.peakPeriods) = true;
gasCost = sum(out.Pg(~peak)) * c.gasOff + sum(out.Pg(peak)) * c.gasPk;
J = dt * (c.nuc * sum(plan.Pn) + gasCost + c.R * plan.R * T + c.VoLL * sum(out.S) ...
    + c.curt * sum(out.C) + c.VoLL * sum(max(0, out.over - cfg.overTol))) ...
    + max(0, plan.E0 - out.E(end)) / cfg.batt.etaC * c.refill + c.battE * plan.Emax ...
    + c.battP * plan.Pb;
end

function plotFigures(outDir, stepT, lagT, emptyT)
% Figures drawn only from the tables saved above.
f = figure('Visible', 'off');
show = stepT.period <= 6;
plot(stepT.period(show), stepT.gasSimulatedMW(show), 'o', ...
     stepT.period(show), stepT.gasClosedFormMW(show), '-');
grid on; xlabel('Half-hour after the step'); ylabel('Average gas output (MW)');
legend('simulateDay', 'Closed form', 'Location', 'southeast');
title('Gas response to a 1000 MW step');
print(f, fullfile(outDir, 'gas_step_response.png'), '-dpng');  close(f);

f = figure('Visible', 'off');
show = lagT.period <= 8;
subplot(2, 1, 1);
stairs(lagT.period(show), lagT.gasMW(show) - lagT.gasMW(end), '-', 'LineWidth', 1.5); hold on;
stairs(lagT.period(show), lagT.batteryMW(show), '--', 'LineWidth', 1.5);
stairs(lagT.period(show), lagT.unservedMW(show), ':', 'LineWidth', 1.5); hold off;
grid on; ylabel('MW'); legend('Gas change from final level', 'Battery output', 'Unserved demand');
title('1000 MW step: battery covers the gas lag');
subplot(2, 1, 2);
stairs(emptyT.period(show), emptyT.plannedBatteryMW(show), '-', 'LineWidth', 1.5); hold on;
stairs(emptyT.period(show), emptyT.batteryMW(show), '--', 'LineWidth', 1.5);
stairs(emptyT.period(show), emptyT.gasMW(show) - emptyT.plannedGasMW(show), '-.', 'LineWidth', 1.5);
stairs(emptyT.period(show), emptyT.unservedMW(show), ':', 'LineWidth', 1.5); hold off;
grid on; xlabel('Half-hour'); ylabel('MW');
legend('Planned battery', 'Delivered battery', 'Gas above plan', 'Unserved demand');
title('Battery at minimum charge while the plan says discharge 1000 MW');
print(f, fullfile(outDir, 'battery_limit_response.png'), '-dpng');  close(f);
end

function writeJSON(file, value)
fid = fopen(file, 'w');
assert(fid >= 0, 'Cannot open %s.', file);
cleanup = onCleanup(@() fclose(fid));
fprintf(fid, '%s\n', jsonencode(value));
end
