function plan = dispatchWindow(netLoadMW, previousMW, fleet, dtHours, options)
%DISPATCHWINDOW Solve one window of Guo et al.'s economic dispatch.
% Fleet bounds are N-by-1 or N-by-W in MW. Ramp limits are N-by-1 in
% MW per dispatch interval. Net load is demand minus exogenous supply.
% Finite slack penalties enable shortage/surplus accounting for GB scenarios.

arguments
    netLoadMW (:,1) double {mustBeFinite, mustBeNonempty}
    previousMW (:,1) double {mustBeFinite, mustBeNonnegative, mustBeNonempty}
    fleet (1,1) struct
    dtHours (1,1) double {mustBeFinite, mustBePositive}
    options.shortageCostPerMWh (1,1) double {mustBePositive} = Inf
    options.surplusCostPerMWh (1,1) double {mustBePositive} = Inf
end

units = numel(previousMW);
periods = numel(netLoadMW);
minMW = expandBounds(fleet.minMW, units, periods);
maxMW = expandBounds(fleet.maxMW, units, periods);
assert(all(minMW <= maxMW, 'all'), 'Each unit minimum must be at most its maximum.');
cost = fleet.marginalCostPerMWh(:);
up = fleet.rampUpMWPerPeriod(:);
down = fleet.rampDownMWPerPeriod(:);
for v = {cost, up, down}
    validateattributes(v{1}, {'double'}, {'size', [units 1], 'finite', 'nonnegative'});
end

% Variables are [P(:); shortage; surplus], with one column of P per interval.
identity = speye(periods);
stepDifference = identity - sparse(2:periods, 1:periods-1, ones(1, periods-1), periods, periods);
generationChange = kron(stepDifference, speye(units));
initial = [previousMW; zeros(units * (periods - 1), 1)];
rampMatrix = [[generationChange; -generationChange], sparse(2 * units * periods, 2 * periods)];
rampLimit = [repmat(up, periods, 1) + initial; repmat(down, periods, 1) - initial];
balance = [kron(identity, sparse(ones(1, units))), identity, -identity];

penalty = [options.shortageCostPerMWh; options.surplusCostPerMWh];
slackUpper = inf(2, 1);
slackUpper(isinf(penalty)) = 0;
penalty(isinf(penalty)) = 0;
objective = dtHours * [repmat(cost, periods, 1); repelem(penalty, periods)];
lower = [minMW(:); zeros(2 * periods, 1)];
upper = [maxMW(:); repelem(slackUpper, periods)];

persistent solverOptions
if isempty(solverOptions)
    solverOptions = optimoptions('linprog', 'Display', 'none');
end
x = solve(objective, upper);
firstShortage = units * periods + 1;
if x(firstShortage) > 1e-7
    % Give service in the interval being dispatched priority over advisory
    % future output. Re-optimize cost with the first shortage fixed.
    priority = zeros(size(objective));
    priority(firstShortage) = 1;
    leastShortage = solve(priority, upper);
    upper(firstShortage) = max(0, leastShortage(firstShortage)) + 1e-8;
    x = solve(objective, upper);
end

plan.generationMW = reshape(x(1:firstShortage-1), units, periods);
plan.shortageMW = x(firstShortage:firstShortage+periods-1);
plan.surplusMW = x(firstShortage+periods:end);
plan.windowCost = objective' * x;

    function solution = solve(c, ub)
        [solution, ~, exitflag, output] = linprog(c, rampMatrix, rampLimit, ...
            balance, netLoadMW, lower, ub, solverOptions);
        if exitflag ~= 1
            error('dispatchWindow:NoSolution', 'Dispatch solve failed: %s', output.message);
        end
    end
end

function bounds = expandBounds(bounds, units, periods)
validateattributes(bounds, {'double'}, {'2d', 'finite', 'nonnegative'});
if isequal(size(bounds), [units, 1])
    bounds = repmat(bounds, 1, periods);
end
assert(isequal(size(bounds), [units, periods]), 'Expected N-by-1 or N-by-W unit bounds.');
end
