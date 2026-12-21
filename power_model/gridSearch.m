function [best, all] = gridSearch(fc, sc, cfg, alphas, VoLL)
% GRIDSEARCH  Our own optimiser: try every plan on a grid, keep the cheapest.
%
%   theta* = argmin over the grid of  Jhat(theta) = (1/N) sum_s J_s(theta)
%
% Every candidate is run on the same SEARCH scenarios sc. Results reported
% in the project use a fresh EVALUATION set, so the winner is not tested on
% the random days it was tuned on.
%
% all = one row per candidate: [R Pb Emax qc qd alpha meanCost LOLP EENS over]
%       over = 1 if surplus exceeded wind + solar by more than cfg.overTol at any time

if nargin < 5, VoLL = cfg.cost.VoLL; end
gr = cfg.grid;
all = [];
bestJ = inf;
for alpha = alphas
  for R = gr.R
    for Pb = gr.Pb
      if Pb == 0, durs = 0; qs = [0 1]; else, durs = gr.dur; qs = gr.q; end
      for dur = durs
        for iq = 1:size(qs, 1)
          th = struct('R', R, 'Pb', Pb, 'Emax', Pb * dur, ...
                      'qc', qs(iq, 1), 'qd', qs(iq, 2), 'alpha', alpha);
          plan = makePlan(fc, th, cfg);
          out  = simulateDay(plan, sc, cfg);
          J    = costOfDay(out, plan, cfg, VoLL);
          Jm   = mean(J);
          all  = [all; R Pb Pb*dur th.qc th.qd alpha Jm ...
                  mean(out.S(:) > cfg.lolpTol) mean(sum(out.S, 2)) * cfg.dt ...
                  any(out.over(:) > cfg.overTol)]; %#ok<AGROW>
          if Jm < bestJ, bestJ = Jm; best = th; end
        end
      end
    end
  end
end
% A winner on the edge of the grid means the true best may lie outside it.
if best.R == max(gr.R) || (best.Pb == max(gr.Pb) && best.Pb > 0) || ...
        (best.Pb > 0 && best.Emax == best.Pb * max(gr.dur)) || ...
        (numel(alphas) > 1 && best.alpha == min(alphas))
    warning('gridSearch:edge', ['Best plan is on the edge of the grid ' ...
        '(R = %g, Pb = %g, Emax = %g, alpha = %g): consider widening cfg.grid.'], ...
        best.R, best.Pb, best.Emax, best.alpha);
end
end
