function powerMW = correlatedRenewablePower(referenceMW, fraction, rho, N)
% Fractional AR(1) error, with nonnegative aggregate generation.
T = numel(referenceMW);
z = zeros(N,T);
z(:,1) = randn(N,1);
for t = 2:T
    z(:,t) = rho*z(:,t-1) + sqrt(1-rho^2)*randn(N,1);
end
powerMW = max(0, referenceMW + fraction*z.*referenceMW);
end
