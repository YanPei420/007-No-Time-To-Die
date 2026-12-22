function cfg = config()
% CONFIG  All model parameters in one place.
%
% VIEWPOINT: we are the SYSTEM OPERATOR minimising total system cost.
% Every cost below is a cost of PRODUCING power (fuel, carbon, holding
% reserve, unserved demand). Market prices are NOT added on top - that
% would count costs twice.
%
% Units: power in MW, energy in MWh, time in hours, money in GBP.

%% Time
cfg.T  = 48;          % half-hours per day
cfg.dt = 0.5;         % length of one period (h)

%% Data
cfg.dataFile   = 'gb_data.csv';  % standard file made by prepareNESO.m (or makeSyntheticData.m)
cfg.caseDates  = [];             % days to study, as yyyymmdd numbers, e.g. [20240117 20240710]
                                 % empty = pick one winter and one summer day automatically

%% Fleet (MW) - wind and solar are modelled as capacity factors x these capacities
cfg.nuc.Pcap   = 6000;    % nuclear capacity
cfg.wind.cap   = 30000;   % wind capacity in the modelled system
cfg.solar.cap  = 20000;   % solar capacity in the modelled system
cfg.gas.Gmax   = 35000;   % total gas capacity
cfg.gas.Gmin   = 0;       % minimum gas output (aggregate fleet)
cfg.gas.tau    = 0.08;    % gas response time constant (h, about 5 min), first-order lag ODE

%% Battery (efficiencies and limits; size comes from the grid search)
cfg.batt.etaC   = 0.94;   % charge efficiency
cfg.batt.etaD   = 0.94;   % discharge efficiency
cfg.batt.Emin   = 0.10;   % minimum state of charge (fraction of Emax), for battery health
cfg.batt.E0frac = 0.50;   % starting state of charge (fraction of Emax)

%% Costs (system operator production costs)
cfg.cost.nuc    = 11;     % GBP/MWh, nuclear: fuel ~$11/MWh = GBP8.46 at $1.30/GBP (World Nuclear Association)
                          % + variable O&M GBP2.62/MWh (LeighFisher for DECC, 2016)
cfg.cost.gasOff = 84;     % GBP/MWh, gas cost off-peak. CCGT: DESNZ 2025 gas 94 p/therm,
                          % 60.2% LHV, VOM GBP4.44 (CEPA-GHD 2025), carbon GBP41.84 UK ETS
                          % + GBP18 CPS
cfg.cost.gasPk  = 128;    % GBP/MWh, gas cost at peak (less efficient peaking plant runs).
                          % OCGT: same inputs, 38.9% LHV, VOM GBP4.76
cfg.cost.peakPeriods = 33:40;   % 16:00-20:00
cfg.cost.R      = 5;      % GBP/MW per h held, paid even if unused; in line with
                          % GB Positive Balancing Reserve clearing prices
                          % (about GBP 4-5/MW/h, NESO BR auctions)
cfg.cost.VoLL   = 6000;   % GBP/MWh, value of lost load: GB's administrative VoLL in
                          % imbalance prices since 1 Nov 2018 (Ofgem decision on BSC
                          % modification P305, 2015). Sensitivity sweep below.
cfg.cost.curt   = 36;     % GBP/MWh of wasted wind/solar. GB 2025: GBP363m curtailment
                          % payments / 10 TWh (Montel)
cfg.cost.refill = cfg.cost.gasOff;  % GBP/MWh, cost of refilling the battery at day end
cfg.cost.battE  = 23;     % GBP per MWh of battery energy CAPACITY per day
cfg.cost.battP  = 13;     % GBP per MW of battery POWER per day
                          % Build cost spread over its life. BNEF 2025 turnkey 2h
                          % $124/kWh and 4h $110/kWh, split into $56/kW + $96/kWh,
                          % at $1.30/GBP, 7.5% over 15 years (capital recovery
                          % factor 0.1133); excludes installation, so a lower bound.
                          % Without it the search always picks the biggest battery,
                          % because storage would be free.

%% Forecast-error model
cfg.meanMethod = 'sample'; % Direct mean of historical forecast errors
cfg.noise = 'normal';      % B1: Gaussian innovations
                           % B2: Student-t sensitivity using 't'
                           % main.m evaluates the same plans under both laws.

%% Monte Carlo
cfg.Nsearch   = 2000;     % scenarios used to choose plans (grid search); plans
                          % stable across two search seeds at 2000, not at 500
cfg.Neval     = 500;      % fresh scenarios used to report results
cfg.seedSearch = 1;       % scenario set 1 (search)
cfg.seedEval   = 2;       % scenario set 2 (evaluation) - never the same as search
cfg.lolpTol    = 100;     % MW: LOLP counts half-hours with more than this unserved.
                          % Smaller misses come from the gas lag inside the half-hour
                          % and would be covered by frequency response.
cfg.overTol    = 100;     % MW: the same tolerance for surplus left after turning off all
                          % wind and solar (gas lagging behind when a forecast error reverses)

%% Strategies
cfg.S1.Rfrac  = 0.10;     % S1: reserve = 10% of mean forecast demand
cfg.S2.q      = 0.99;     % S2: reserve = 99th percentile of net error
cfg.fixedBatt = [2000 2];      % S1/S2 battery: [power MW, duration h]
cfg.fixedQ    = [0.25 0.75];   % S1/S2 battery thresholds as quantiles of the residual

% Grid for S3/S4 (stochastic optimisation by grid search)
cfg.grid.R     = 0:1000:14000;         % reserve (MW)
cfg.grid.Pb    = [0 1000 2000 4000 6000 8000 12000 16000];   % battery power (MW)
cfg.grid.dur   = [1 2 4 6 8];              % battery duration (h): Emax = Pb x dur
cfg.grid.q     = [0.05 0.95; 0.10 0.90; 0.25 0.75; 0.40 0.60];  % [charge, discharge] quantiles
cfg.grid.alpha = [1 0.9 0.8 0.7 0.6 0.5];   % S4 nuclear minimum fraction (1 = no flex)

%% Nuclear flex (S4)
cfg.nuc.ramp   = 0.05;    % max change per half-hour, fraction of Pcap

%% Extension A: xenon (set cfg.xe.use = true to switch on)
cfg.xe.use   = false;
cfg.xe.lamI  = log(2)/6.6;   % iodine-135 decay rate (1/h)
cfg.xe.lamX  = log(2)/9.2;   % xenon-135 decay rate (1/h)
cfg.xe.beta  = 0.3;          % xenon burn-off rate at full power (1/h)
cfg.xe.fd    = 0.05;         % share of xenon made directly by fission
cfg.xe.k     = 1.5;          % power cap: pmax = 1 - k (X - 1)

%% Extension B: swing equation (separate seconds-long simulation)
cfg.sw.f0    = 50;     % Hz
cfg.sw.Hnuc  = 6;      % inertia constant of nuclear units (s)
cfg.sw.Hgas  = 4.5;    % inertia constant of gas units (s)
cfg.sw.D     = 1;      % load damping (pu)
cfg.sw.K     = 10;     % frequency response gain (pu)
cfg.sw.Tgov  = 2;      % response time of conventional plant (s)
cfg.sw.Kb    = 5;      % battery fast-response gain (pu)
cfg.sw.Tb    = 0.5;    % battery response time (s)
cfg.sw.lossMW = 1500;  % size of the sudden loss (MW)
cfg.sw.tEnd  = 30;     % simulate 30 s after the trip

%% VoLL sensitivity sweep (GBP/MWh)
%   3000  administrative VoLL from Nov 2015 to Nov 2018 (Ofgem, P305 decision, 2015)
%   6000  administrative VoLL since Nov 2018 (same decision)
%   12000 a value between the administrative and estimated VoLL
%   16950 estimated VoLL used to set GB's reliability standard
%         (DECC, Reliability Standard Methodology, 2013), based on London
%         Economics' estimate of 16,940 (2013)
cfg.VoLLsweep = [3000 6000 12000 16950];
end
