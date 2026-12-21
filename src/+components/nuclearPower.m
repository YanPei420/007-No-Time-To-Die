function powerMW = nuclearPower(scheduledMW, nScenarios)
% Base model: nuclear follows its fixed historical output profile.
% A bounded ramp/turn-down decision belongs to the later S4 extension.
powerMW = repmat(scheduledMW, nScenarios, 1);
end
