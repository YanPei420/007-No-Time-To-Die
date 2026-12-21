function plotErrorValidation(folder)
%PLOTERRORVALIDATION Redraw the ten figures from saved numeric tables only.
if nargin<1
    folder = fullfile(fileparts(mfilename('fullpath')),'data','error_validation');
end
read = @(name) readtable(fullfile(folder,[name '.csv']),'TextType','string');
sources = ["Demand","Wind","Solar","Net"];
methods = ["intercept","sample"];
names = ["Regression intercept","Sample mean"];
laws = ["normal","t"];
lawNames = ["Gaussian","Student-t"];
styles = {'k-','b--','r-.'};
key = {'Observed Q4','B1 Gaussian','B2 Student-t'};

P = read('historical_period_statistics');
M = read('historical_monthly_statistics');
fig = canvas();
for k = 1:3
    subplot(2,2,k); hold on
    for split = ["training","validation"]
        t = P(P.source==sources(k) & P.split==split,:);
        plot(t.period,t.biasMW,'LineWidth',1.4);
    end
    decorate(sources(k)+" bias",'Settlement period','Mean error (MW)');
    legend('Training','Held out','Location','best');
end
subplot(2,2,4); hold on
for k = 1:4
    t = M(M.source==sources(k),:);
    plot(t.month,t.maeMW,'-o');
end
decorate('Monthly forecast errors','Month','MAE (MW)'); legend(sources);
savePlot(fig,folder,'historical_error_statistics');

T = read('estimator_comparison');
fig = canvas();
fields = {'mu','a','b','oneStepRMSEMW'};
titles = {'Training mean','Persistence','Innovation scale','Held-out one-step RMSE'};
units = {'MW','AR(1) slope','MW','MW'};
for j = 1:4
    subplot(2,2,j);
    vals = reshape(T.(fields{j}),3,2);
    series = names;
    if j==1
        vals = [T.trainingMean(1:3) vals]; %#ok<AGROW>
        series = ["Observed" names];
    end
    bar(vals); xticks(1:3); xticklabels(sources(1:3));
    decorate(titles{j},'Source',units{j}); legend(series,'Location','best');
end
sgtitle('Solar training parameters use daylight-normalised errors');
savePlot(fig,folder,'ou_estimator_comparison');

Q = read('residual_qq');
fig = canvas();
for m = 1:2
    for k = 1:3
        t = Q(Q.method==methods(m) & Q.source==sources(k),:);
        subplot(2,3,3*(m-1)+k);
        plot(t.gaussian,t.residual,'b.',t.student,t.residual,'r.');
        hold on
        limits = xlim;
        plot(limits,limits,'k--');
        decorate(sources(k)+" / "+names(m),'Theoretical quantile','Fitted residual quantile');
        if k==1, legend('Gaussian','Student-t or fallback','Equality','Location','best'); end
    end
end
sgtitle('Training residual Q–Q plots with unit-variance references');
savePlot(fig,folder,'residual_qq');

% Compare sample-mean scenarios with held-out observations.
B = read('distribution_bins');
Q = read('error_quantiles');
A = read('autocorrelation');
fig = canvas();
for k = 1:3
    subplot(2,3,k); hold on
    for j = 1:3
        t = select(B,sources(k),j);
        t = t(isfinite(t.lowerMW) & isfinite(t.upperMW),:);
        plot((t.lowerMW+t.upperMW)/2,t.probability,styles{j},'LineWidth',1.3);
    end
    decorate(sources(k),'Error (MW)','Probability per 250 MW bin');
    if k==1, legend(key); end
    subplot(2,3,k+3); hold on
    for j = 1:3
        t = select(Q,sources(k),j);
        plot(1:height(t),t.errorMW,styles{j},'Marker','o');
    end
    xticks(1:height(t)); xticklabels(string(100*t.probability));
    decorate(sources(k)+" tails",'Percentile','Error (MW)');
end
sgtitle('Q4 errors after physical limits, with daylight solar only');
savePlot(fig,folder,'error_distributions_q4_2025');

fig = canvas();
for k = 1:4
    subplot(2,2,k); hold on
    for j = 1:3
        t = select(A,sources(k),j);
        plot(t.hours,t.rho,styles{j},'LineWidth',1.5);
    end
    t = A(A.source==sources(k) & A.stage=="training",:);
    plot(t.hours,t.rho,'m:','LineWidth',1.8);
    series = [string(key) "Observed training"];
    if k<4
        t = A(A.source==sources(k) & A.method=="sample" & A.stage=="theory",:);
        plot(t.hours,t.rho,'g--');
        series(end+1) = "Latent AR(1) theory"; %#ok<AGROW>
    end
    decorate(sources(k)+" persistence",'Lag (hours)','Correlation');
    legend(series,'Location','best');
end
savePlot(fig,folder,'error_autocorrelation_q4_2025');

C = read('correlation_matrices');
fig = canvas();
subplot(2,4,1);
matrixPlot(C(C.method=="sample" & C.stage=="trainingResiduals",:),sources,"Training residuals");
for j = 1:2
    variant = C.method=="sample" & C.noise==laws(j);
    subplot(2,4,j+1);
    matrixPlot(C(variant & C.stage=="innovations",:),sources,string(key{j+1})+" innovations");
    subplot(2,4,j+6);
    matrixPlot(C(variant & C.stage=="physical",:),sources,string(key{j+1})+" Q4 errors");
end
subplot(2,4,5); matrixPlot(C(C.stage=="training",:),sources,"Training errors");
subplot(2,4,6); matrixPlot(C(C.stage=="historical",:),sources,"Observed Q4 errors");
savePlot(fig,folder,'error_correlation_matrices');

X = read('reserve_exceedance');
D = read('net_error_statistics');
fig = canvas();
for j = 1:3
    subplot(2,2,1); hold on
    t = select(B,"Net",j);
    t = t(isfinite(t.lowerMW) & isfinite(t.upperMW),:);
    plot((t.lowerMW+t.upperMW)/2,t.probability,styles{j});
    decorate('Net demand errors','Error (MW)','Probability per 250 MW bin');
    subplot(2,2,2); hold on
    t = select(Q,"Net",j);
    plot(1:height(t),t.errorMW,styles{j},'Marker','o');
    xticks(1:height(t)); xticklabels(string(100*t.probability));
    decorate('Net error quantiles','Percentile','Error (MW)');
    subplot(2,2,3); hold on
    t = select(X,"Net",j);
    plot(t.reserveMW,t.probability,styles{j});
    decorate('Forecast error above reserve','Reserve (MW)','Exceedance probability');
    subplot(2,2,4); hold on
    t = select(D,"Net",j);
    plot(1:height(t),t.meanDailyMaxMW,styles{j});
    decorate('Daily maximum net error','Held-out day','Observed or path mean (MW)');
end
legend(key,'Location','best');
savePlot(fig,folder,'net_error_distribution');

C = read('interval_coverage');
fig = canvas();
for k = 1:4
    subplot(2,4,k); hold on
    plot([0.5 1],[0.5 1],'k:','HandleVisibility','off');
    for m = 1:2
        for j = 1:2
            t = C(C.source==sources(k) & C.method==methods(m) & C.noise==laws(j),:);
            for panel = [k k+4]
                subplot(2,4,panel); hold on
                y = t.coverage;
                if panel>4, y=t.meanWidthMW; end
                plot(t.nominal,y,'-o','DisplayName',names(m)+" / "+lawNames(j));
            end
        end
    end
    subplot(2,4,k); decorate(sources(k),'Nominal coverage','Observed coverage');
    subplot(2,4,k+4); decorate(sources(k),'Nominal coverage','Mean width (MW)');
    if k==1, legend('Location','best'); end
end
savePlot(fig,folder,'error_interval_coverage');

C = read('solar_capacity_comparison');
T = read('solar_capacity_statistics');
fig = canvas();
subplot(2,3,1); plot([C.forecastCapacity C.actualCapacity]);
decorate('Published solar capacities','Half-hour index','Capacity (MW)');
legend('Forecast','Historical');
subplot(2,3,2); plot(C.actualCapacity-C.forecastCapacity);
decorate('Historical minus forecast capacity','Half-hour index','Difference (MW)');
subplot(2,3,3); hold on
for def = ["separate","commonForecast","commonActual"]
    x = sort(C.(def)(C.daylight==1));
    plot(x,(1:numel(x))/numel(x),'LineWidth',1.2);
end
decorate('Daylight error distributions','Error (MW)','Cumulative probability');
legend('Separate','Common forecast','Common historical');
subplot(2,3,6); plot(C.effect);
decorate('Separate minus common forecast','Half-hour index','Error change (MW)');
for j = 1:2
    subplot(2,3,j+3); hold on
    for def = ["separate","commonForecast","commonActual"]
        t = T(T.definition==def,:);
        if j==1, y=t.meanMW; else, y=t.sdMW; end
        plot(t.month,y,'-o');
    end
    if j==1, name='Daylight bias'; else, name='Daylight standard deviation'; end
    decorate(name,'Month','MW'); legend('Separate','Common forecast','Common historical');
end
savePlot(fig,folder,'solar_capacity_sensitivity');

T = read('scenario_examples');
T = T(T.method=="sample" & T.noise=="normal",:);
days = unique(T.day);
fig = canvas();
for d = 1:numel(days)
    for k = 1:4
        subplot(numel(days),4,4*(d-1)+k);
        t = T(T.day==days(d) & T.source==sources(k),:);
        fill([t.period;flipud(t.period)],[t.lowerMW;flipud(t.upperMW)], ...
            [0.82 0.91 1],'EdgeColor','none'); hold on
        plot(t.period,t.forecastMW,'b--',t.period,t.outturnMW,'k-',t.period,t.medianMW,'r-.');
        decorate(sources(k)+" / "+string(days(d)),'Period','Power (MW)');
        if d==1 && k==1, legend('90% interval','Forecast','Outturn','Median'); end
    end
end
sgtitle('First complete day of each validation month, B1 Gaussian scenarios');
savePlot(fig,folder,'held_out_scenario_examples');
end

function t = select(T,source,index)
if index==1
    keep = T.stage=="historical";
else
    laws = ["normal","t"];
    keep = T.stage=="physical" & T.method=="sample" & T.noise==laws(index-1);
end
t = T(keep & T.source==source,:);
end

function matrixPlot(t,sources,heading)
M = nan(3);
for i = 1:height(t)
    a = find(sources==t.first(i));
    b = find(sources==t.second(i));
    M(a,b) = t.rho(i); M(b,a) = t.rho(i);
end
imagesc(M,[-1 1]); axis square; colorbar
xticks(1:3); yticks(1:3); xticklabels(sources(1:3)); yticklabels(sources(1:3));
for a = 1:3
    for b = 1:3
        text(b,a,sprintf('%.3f',M(a,b)),'HorizontalAlignment','center','BackgroundColor','w');
    end
end
title(heading);
end

function fig = canvas()
fig = figure('Visible','off','Color','w','Position',[100 100 1520 900]);
end

function decorate(heading,x,y)
grid on; title(heading); xlabel(x); ylabel(y);
end

function savePlot(fig,folder,name)
cleanup = onCleanup(@() close(fig));
print(fig,fullfile(folder,[name '.png']),'-dpng','-r180');
end
