function reviewDispatchSensitivity(outDir)
%REVIEWDISPATCHSENSITIVITY Replay selected plans without repeating the search.
here = fileparts(mfilename('fullpath'));
if nargin==0, outDir=fullfile(here,'results'); end
root = fileparts(fileparts(here));
oldPath = path; oldRng = rng;
cleanup = onCleanup(@() restoreSession(oldPath,oldRng)); %#ok<NASGU>
addpath(fullfile(root,'power_model'));
base = config();
data = prepareDispatchInputs(fullfile(root,'data'));
F = fitAllErrors(data,base,base.meanMethod);
r = readtable(fullfile(outDir,'results.csv'),'TextType','string');
assert(height(r)==28);
labels = ["baseline","wind_low","wind_high","gas_fast","gas_slow","long_storage","end_credit"];
wind = table();
for day = [20250109 20250525]
    fc = dayForecast(data,find(data.date==day),base);
    for strategy = ["S3","S4"]
        group = r(r.date==day & r.strategy==strategy,:);
        assert(isequal(sort(group.experiment)',sort(labels)));
        b = group(group.experiment=="baseline",:);
        for label = labels
            row = group(group.experiment==label,:);
            cfg = base;
            cfg.gas.tau = row.gasTauMinutes/60;
            fit = F;
            if startsWith(label,"wind")
                fit.W.a = exp(log(row.latentWindRho6h)/12);
                fit.W.b = F.W.sd*sqrt(1-fit.W.a^2);
            end
            [sc,diag] = genScenarios(fc,fit,cfg.Neval,cfg.seedEval,cfg.noise);
            if strategy=="S3" && (label=="baseline" || startsWith(label,"wind"))
                w = table(day,label,fit.W.a,fit.W.b,fit.W.sd,fit.W.a^12, ...
                    lagSix(diag.rawWindError),lagSix(sc.W-fc.W),mean(diag.windClipped(:)), ...
                    'VariableNames',{'date','experiment','arCoefficient','innovationSD_MW', ...
                    'stationarySD_MW','targetRho6h','rawRho6h','physicalRho6h','clippedShare'});
                wind = [wind;w]; %#ok<AGROW>
            end
            useCredit = label=="end_credit";
            [cost,m,credit] = score(row,sc,fc,cfg,useCredit);
            [fixed,fixedMetrics] = score(b,sc,fc,cfg,useCredit);
            if label=="baseline", reference=cost; end
            delta=cost-reference;
            gain=fixed-cost;
            actual=[mean(cost)/1000,m.Jci/1000,m.EENS,m.LOLP,m.Curt,mean(credit)/1000, ...
                mean(fixed)/1000,fixedMetrics.EENS,mean(delta)/1000,ci(delta),mean(gain)/1000,ci(gain)];
            saved=[row.costKGBP,row.costCI95,row.EENSMWh,row.LOLP,row.curtailedMWh,row.creditKGBP, ...
                row.fixedCostKGBP,row.fixedEENSMWh,row.deltaCostKGBP,row.deltaCI95, ...
                row.reselectionSavingKGBP,row.reselectionCI95];
            assert(max(abs(actual-saved))<1e-6,'Replay mismatch for %d %s %s',day,strategy,label);
            if label=="long_storage"
                assert(row.searchCostKGBP<=b.searchCostKGBP+1e-7);
            end
            assert(row.durationHours<=row.maxDurationHours && row.powerMW*row.durationHours==row.energyMWh);
        end
    end
end
assert(height(wind)==6 && max(wind.stationarySD_MW)-min(wind.stationarySD_MW)<1e-6);
writetable(wind,fullfile(outDir,'wind_diagnostics.csv'));
% Keep the valuation change out of the physical sensitivity chart.
drawComparison(r,labels(2:5),outDir);
fprintf('Verified all 28 rows and saved wind diagnostics and comparison figure.\n');
end

function [J,m,credit] = score(row,sc,fc,cfg,enabled)
th = struct('R',row.reserveMW,'Pb',row.powerMW,'Emax',row.energyMWh, ...
    'alpha',row.nuclearMinFraction,'qc',row.chargeQuantile,'qd',row.dischargeQuantile);
plan = makePlan(fc,th,cfg);
out = simulateDay(plan,sc,cfg);
credit = zeros(cfg.Neval,1);
if enabled
    excess = out.E(:,end) - plan.E0;
    mask = excess>0;
    credit(mask)=excess(mask)*cfg.cost.gasOff*cfg.batt.etaD;
end
J=costOfDay(out,plan,cfg)-credit;
m=metrics(out,J,cfg);
end

function rho = lagSix(x)
a=x(:,1:end-12); b=x(:,13:end);
C=corrcoef(a(:),b(:));
rho=C(1,2);
end

function h=ci(x)
h=1.96*std(x)/sqrt(numel(x))/1000;
end

function drawComparison(r,labels,outDir)
fig = figure('Visible','off','Color','white','Position',[10 10 1250 790]);
cleanup = onCleanup(@() close(fig)); %#ok<NASGU>
layout = tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
names = {'Wind: 0.4165','Wind: 0.6470','Gas: 2.4 min','Gas: 9.6 min'};
colors = [0.06 0.32 0.55; 0.79 0.29 0.07];
ink = [0.12 0.18 0.24];
dates = [20250109 20250525];
titles = ["9 January 2025","25 May 2025"];
for panel=1:4
    k=1+mod(panel-1,2);
    ax=nexttile(layout); hold(ax,'on');
    xline(ax,0,'-','Color',[.5 .5 .5],'HandleVisibility','off');
    for s=1:2
        z=r(r.date==dates(k) & r.strategy==("S"+string(s+2)),:);
        [~,idx]=ismember(labels,z.experiment);
        if panel<=2
            x=z.deltaCostKGBP(idx); h=z.deltaCI95(idx);
            label='Change in daily cost (GBP thousands)';
        else
            x=z.EENSMWh(idx); h=z.EENSCI95(idx);
            label='Expected unserved energy (MWh/day)';
        end
        y=(1:numel(labels))' + (s-1.5)*0.32;
        errorbar(ax,x(:),y,h(:),'horizontal','o','LineStyle','none', ...
            'MarkerFaceColor',colors(s,:),'Color',colors(s,:),'LineWidth',1.5, ...
            'DisplayName',sprintf('S%d',s+2));
    end
    set(ax,'YDir','reverse','YTick',1:numel(labels),'YTickLabel',names,'YLim',[.5 numel(labels)+.5], ...
        'FontSize',10,'XGrid','on','GridAlpha',.16,'Box','off', ...
        'Color','white','XColor',ink,'YColor',ink,'GridColor',ink);
    xlabel(ax,label,'Color',ink); title(ax,titles(k),'Color',ink);
    if panel==1
        lg=legend(ax,'Orientation','horizontal','Box','off','TextColor',ink);
        lg.Layout.Tile='north';
    end
end
title(layout,{'Wind persistence and gas response time', ...
    'Cost changes from baseline and unserved energy for 500 scenarios per case (95% intervals)'}, ...
    'FontSize',14,'Color',ink);
exportgraphics(fig,fullfile(outDir,'comparison.png'),'Resolution',150,'BackgroundColor','white');
end

function restoreSession(oldPath,oldRng)
path(oldPath);
rng(oldRng);
end
