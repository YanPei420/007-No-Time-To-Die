function makeSyntheticData(outFile, nDays, seed)
% MAKESYNTHETICDATA  Fake GB-like data in the same format as prepareNESO.m.
%
%   makeSyntheticData('gb_data_synthetic.csv', 730, 42)
%
% FOR TESTING THE CODE ONLY - never report results from this file.
% It lets the whole pipeline run before the real NESO data is ready.
% Two clock-change days (46 and 50 periods) are included on purpose, to
% check that the cleaning step drops them.

if nargin < 1, outFile = 'gb_data_synthetic.csv'; end
if nargin < 2, nDays = 730; end
if nargin < 3, seed = 42; end
rand('seed', seed); randn('seed', seed);   %#ok<RAND> works in MATLAB and Octave

T = 48; t = (1:T) - 0.5;                    % half-hour mid-points (h = t/2)
h = t / 2;
day0 = datenum(2023, 1, 1);
rows = [];
wWeather = 0;                               % slow wind "weather" state
for d = 1:nDays
    dn = day0 + d - 1;
    dv = datevec(dn);
    doy = dn - datenum(dv(1), 1, 1) + 1;
    winter = cos(2 * pi * (doy - 15) / 365);          % +1 mid-Jan, -1 mid-Jul

    % Demand: daily shape + season (MW)
    shape = 0.80 + 0.12 * exp(-((h - 8.5) / 2).^2) + 0.25 * exp(-((h - 18) / 2.2).^2) ...
          + 0.10 * (h > 7 & h < 22);
    Dbase = (24000 + 5000 * winter) * shape;

    % Wind capacity factor: weather persists over days
    wWeather = 0.8 * wWeather + 0.6 * randn;
    wcf = 1 ./ (1 + exp(-(wWeather - 0.3 + 0.5 * winter + 0.3 * sin(2 * pi * h / 24))));

    % Solar: clear-sky shape by season x cloudiness
    dayLen = 12 - 4 * winter;  sunrise = 12 - dayLen / 2;
    clear = max(0, sin(pi * (h - sunrise) / dayLen)) * (0.55 - 0.25 * winter);
    cloud = min(1, max(0.15, 0.6 + 0.25 * randn));
    vcf = clear * cloud;

    % Forecast errors (AR(1), correlated a little: high demand error <-> low wind)
    eD = zeros(1, T); eW = zeros(1, T); eV = zeros(1, T);
    zD = randn(1, T); zW = -0.3 * zD + sqrt(1 - 0.09) * randn(1, T); zV = randn(1, T);
    eD(1) = 700 * zD(1); eW(1) = 0.06 * zW(1); eV(1) = 0.15 * zV(1);
    for k = 1:T-1
        eD(k+1) = 150 + 0.92 * (eD(k) - 150) + 250 * zD(k+1);
        eW(k+1) = 0.95 * eW(k) + 0.02 * zW(k+1);
        eV(k+1) = 0.90 * eV(k) + 0.06 * zV(k+1);
    end
    g = clear / max(max(clear), 1e-9);

    D_act = Dbase + 400 * randn;
    D_fc  = D_act - eD;
    Wcf_act = wcf;  Wcf_fc = min(max(wcf - eW, 0), 1);
    Vcf_act = vcf;  Vcf_fc = max(vcf - eV .* g .* (0.55 - 0.25 * winter), 0);

    np = T;
    if d == 85,  np = 46; end              % spring clock change
    if d == 302, np = 50; end              % autumn clock change
    idx = mod(0:np-1, T) + 1;
    datenumber = dv(1) * 10000 + dv(2) * 100 + dv(3);
    rows = [rows; repmat(datenumber, np, 1) (1:np)' D_act(idx)' D_fc(idx)' ...
            Wcf_act(idx)' Wcf_fc(idx)' Vcf_act(idx)' Vcf_fc(idx)']; %#ok<AGROW>
end

fid = fopen(outFile, 'w');
fprintf(fid, 'date,period,D_act,D_fc,Wcf_act,Wcf_fc,Vcf_act,Vcf_fc\n');
fprintf(fid, '%d,%d,%.1f,%.1f,%.5f,%.5f,%.5f,%.5f\n', rows');
fclose(fid);
fprintf('SYNTHETIC test data: %d rows written to %s\n', size(rows, 1), outFile);
end
