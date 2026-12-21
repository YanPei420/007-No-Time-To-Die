function result = simulateCCGTUnit(unit, commandMW, initial)
% CCGT unit: use its own declared MEL/SEL, ramp and commitment times.
if unit.modelClass ~= "CCGT"
    error('simulateCCGTUnit requires a CCGT unit');
end
result = simulateDeclaredGasUnit(unit, commandMW, initial);
end
