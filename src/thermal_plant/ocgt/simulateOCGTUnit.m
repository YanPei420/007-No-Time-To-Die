function result = simulateOCGTUnit(unit, commandMW, initial)
% OCGT unit: zero-output standby, notice-to-start and min-time constraints.
if unit.modelClass ~= "OCGT"
    error('simulateOCGTUnit requires an OCGT unit');
end
result = simulateDeclaredGasUnit(unit, commandMW, initial);
end
