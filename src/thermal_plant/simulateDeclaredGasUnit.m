function result = simulateDeclaredGasUnit(unit, commandMW, initial)
% Minute-grid dispatch using dated MEL/SEL/RURE/RDRE/MZT/MNZT/NDZ values.
% This is an operational envelope, not a thermodynamic turbine model.
if ~isequal(size(commandMW), [48 1]) || any(~isfinite(commandMW))
    error('commandMW must be a finite 48x1 vector');
end
if ~isstruct(initial) || ~all(isfield(initial, ...
        {'powerMW','onMinutes','offMinutes'}))
    error('initial must have powerMW, onMinutes and offMinutes');
end
p = initial.powerMW;
onMin = initial.onMinutes;
offMin = initial.offMinutes;
if p < 0 || p > unit.melMW || onMin < 0 || offMin < 0
    error('Invalid initial operating state');
end
if p > 0 && offMin > 0 || p == 0 && onMin > 0
    error('Initial on/off durations contradict powerMW');
end
noticeElapsed = 0;
minuteMW = zeros(1440, 1);
for m = 1:1440
    k = ceil(m / 30);
    demand = max(0, commandMW(k));
    if p > 0
        if demand == 0 && onMin >= unit.minNonzeroMin
            target = 0;
        else
            target = max(unit.selMW, min(unit.melMW, demand));
        end
        p = min(p + unit.rampUpMWPerMin, ...
            max(p - unit.rampDownMWPerMin, target));
        if p <= 1e-9
            p = 0;
            offMin = 1;
            onMin = 0;
        else
            onMin = onMin + 1;
        end
        noticeElapsed = 0;
    elseif demand > 0 && offMin >= unit.minZeroMin
        noticeElapsed = noticeElapsed + 1;
        if noticeElapsed >= unit.noticeFromZeroMin
            % Sub-SEL values during startup are transitional output.
            target = max(unit.selMW, min(unit.melMW, demand));
            p = min(unit.rampUpMWPerMin, target);
            onMin = 1;
            offMin = 0;
        else
            offMin = offMin + 1;
        end
    else
        noticeElapsed = 0;
        offMin = offMin + 1;
    end
    minuteMW(m) = p;
end
averageMW = mean(reshape(minuteMW, 30, 48), 1)';
result.bmUnit = unit.bmUnit;
result.modelClass = unit.modelClass;
result.commandMW = commandMW;
result.averageMW = averageMW;
result.endMW = minuteMW(30:30:end);
result.minuteMW = minuteMW;
result.energyMWh = sum(minuteMW) / 60;
result.finalPowerMW = p;
result.finalOnMinutes = onMin;
result.finalOffMinutes = offMin;
end
