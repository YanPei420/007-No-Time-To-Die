function [theta, tried] = strategyTheta(name, fc, F, cfg, scSearch, VoLL)
% STRATEGYTHETA  Choose the plan's decisions for strategy S1, S2, S3 or S4.
%
%   S1  deterministic + fixed margin: R = 10% of mean forecast demand
%   S2  quantile reserve: R = 99th percentile of historical net error
%       (eD - eW - eV, positive = short)
%   S3  stochastic optimisation: grid search over R, battery size and
%       thresholds, keeping the lowest mean cost on the SEARCH scenarios
%   S4  S3 + nuclear flex (alpha added to the grid)
%
% tried = every candidate the search ran (see gridSearch); empty for S1 and S2

if nargin < 6, VoLL = cfg.cost.VoLL; end
fixed.Pb = cfg.fixedBatt(1);  fixed.Emax = cfg.fixedBatt(1) * cfg.fixedBatt(2);
fixed.qc = cfg.fixedQ(1);     fixed.qd = cfg.fixedQ(2);  fixed.alpha = 1;
tried = zeros(0, 10);

switch name
    case 'S1'
        theta = fixed;  theta.R = cfg.S1.Rfrac * mean(fc.D);
    case 'S2'
        netErr = F.eD - F.eW - F.eV;
        theta = fixed;  theta.R = myQuantile(netErr(:), cfg.S2.q);
    case 'S3'
        [theta, tried] = gridSearch(fc, scSearch, cfg, 1, VoLL);
    case 'S4'
        [theta, tried] = gridSearch(fc, scSearch, cfg, cfg.grid.alpha, VoLL);
    otherwise
        error('Unknown strategy %s', name);
end
theta.R = min(theta.R, cfg.gas.Gmax - cfg.gas.Gmin);
end
