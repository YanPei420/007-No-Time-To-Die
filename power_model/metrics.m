function m = metrics(out, J, cfg)
% METRICS  Cost and reliability measures over N scenarios, with 95% CIs.
%
%   LOLP  = fraction of all half-hours with shortfall > cfg.lolpTol MW
%           (LOLPstrict counts any shortfall at all). Its CI treats each
%           scenario day as one sample: L_i = fraction of day i's half-hours
%           with shortfall, LOLP = mean(L), because half-hours within a day
%           are correlated and are not independent samples.
%   EENS  = mean unserved energy per day (MWh/day)
%   Surplus = mean surplus per day left after turning off all wind and solar,
%           counting any size, not only above cfg.overTol (MWh/day)
%   Curt  = mean curtailed wind + solar per day (MWh/day)
%   95% CI on a mean = mean +/- 1.96 std / sqrt(N)

dt = cfg.dt;  N = numel(J);
m.N = N;
m.cost = J;
m.Jmean = mean(J);  m.Jsd = std(J);
m.Jci = ci95(J);
m.Jp5 = myQuantile(J, 0.05);  m.Jp95 = myQuantile(J, 0.95);

L            = mean(out.S > cfg.lolpTol, 2);    % per-day LOLP, N x 1
m.LOLP       = mean(L);
m.LOLPstrict = mean(out.S(:) > 0);
m.LOLPci     = ci95(L);                         % +/- half-width over scenario days

eens = sum(out.S, 2) * dt;  m.EENS = mean(eens);  m.EENSci = ci95(eens);
curt = sum(out.C, 2) * dt;  m.Curt = mean(curt);  m.Curtci = ci95(curt);
surp = sum(out.over, 2) * dt;  m.Surplus = mean(surp);  m.SurplusCI = ci95(surp);
end

function hw = ci95(x)
% half-width of the 95% confidence interval on the mean
hw = 1.96 * std(x) / sqrt(numel(x));
end
