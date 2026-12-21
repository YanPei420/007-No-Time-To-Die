function J = costOfDay(out, plan, cfg, VoLL)
% COSTOFDAY  Total system cost of each scenario (N x 1, GBP).  Doc section 6.
%
% J = sum over t of [ c_n Pn + c_g(t) Pg + c_R R + VoLL S + c_curt C
%                     + VoLL max(0, over - overTol) ] dt
%     + battery correction
%
% SYSTEM OPERATOR VIEW: production costs only, no market prices on top.
% Every MW term is multiplied by dt = 0.5 h to turn it into MWh.
% Used reserve is already inside Pg (paid at the gas price); c_R R is the
% cost of HOLDING it. The battery correction charges for any energy it used
% and did not put back by the end of the day (refilled at cfg.cost.refill),
% so energy already in the battery at the start is never free.
% The battery's build cost (cfg.cost.battE per MWh of energy capacity plus
% cfg.cost.battP per MW of power, per day) is added too, so a bigger battery
% has to earn its keep.
% Surplus left after turning off all wind and solar (over) needs emergency
% action, just like unserved demand, so the part above cfg.overTol also costs
% VoLL. Up to overTol it is free: frequency response covers it.

if nargin < 4, VoLL = cfg.cost.VoLL; end
c = cfg.cost;  dt = cfg.dt;  T = size(out.S, 2);
cg = c.gasOff * ones(1, T);  cg(c.peakPeriods) = c.gasPk;

perPeriod = c.nuc * plan.Pn + cg .* out.Pg + c.R * plan.R + VoLL * out.S + c.curt * out.C ...
            + VoLL * max(0, out.over - cfg.overTol);
J = sum(perPeriod, 2) * dt;
J = J + max(0, plan.E0 - out.E(:, end)) / cfg.batt.etaC * c.refill;
J = J + c.battE * plan.Emax + c.battP * plan.Pb;
end
