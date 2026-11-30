load('..\LoadAnalysis.mat');
PpvNom=[zeros(6,1);0;82.0949027179152;276.636238899912;475.288345085980;631.774672334565;737.349748403914;804.162152247821;739.644861346678;597.131151617908;469.982010069136;310.860548059486;136.368545084730;41.1278972787748;zeros(5,1)];

Ppv = PpvNom/max(PpvNom) * 50;

nSteps = 24;
step_size = 1;

renewable_av = Ppv(:);
renewable_curtail_cost = 0*linspace(0.05, 0, nSteps);

load_ratio_HiLoPty = 0.1;

load_data_HiPty = profiloMedio*load_ratio_HiLoPty;
load_data_LoPty = profiloMedio*(1-load_ratio_HiLoPty);
load_curtail_cost_LoPty = 0.5;
load_curtail_cost_HiPty = 1;

%[0.100000000000000 0.899649840000000;0.500000000000000 0.339867717000000;0.750000000000000 0.306547353000000;1 0.304881335000000];
%[0.100000000000000 0.712222790000000;0.500000000000000 0.362358963000000;0.750000000000000 0.316543462000000;1 0.299883280000000];
%[0.1 0.018742705; 0.5	0.093713525; 0.75	0.140570288; 1	0.18742705]; 

fuel_consumption_function = [0.100000000000000 0.899649840000000;0.500000000000000 0.339867717000000;0.750000000000000 0.306547353000000;1 0.304881335000000];
fuel_price= 1;
pDiesel = 20; %Diesel capacity (kW)
maintenance_diesel = 0.5; %Diesel hourly maintenance cost $/h

PinvPMax = 60; %Inverter capacity in supplying to AC (kW)
PinvNMax = 60; %Inverter capacity in absorbing power from AC to DC (kW)
eta_inv = 0.96; %Efficiency of the inverter (-)

PbattPMax = 90; %Battery max power in discharge (kW)
PbattNMax = 90; %Battery max power in charge (kW)
Ebmax = 375; %Battery capacity (kWh)
Ebmin = 75; %Battery minumum level (kWh)
Ebin = 100; %Battery initial energy (kWh)
Ebobj = Ebin; %Battery energy objective at the end of the optimization period (kWh)
eta_batt = 0.98; % Efficiency of the battery converter (-)
squilibrium_cost = fuel_consumption_function(end,1)*fuel_consumption_function(end,2)*.9; %Cost of overusing the battery down the objective value ($/kWh)

Tmax = 300; %maximum value of the fuel tank (l) (not used)
Tin =100; %Initial liters available in the fuel tank (l)

x0 = []; %initial solving point (used for the solver). If none, put [];

%cplex options
cplex_options = cplexoptimset('cplex');
%cplex_options.exportmodel='model.sav';
cplex_options.threads = 8;
cplex_options.parallel = 0; %opportunistic parallel search: less syncronization among threads but solution less repeatible
cplex_options.output.clonelog = -1;

nD = size(fuel_consumption_function, 1) - 1;
tic
for i=1:50
    [x, fobiettivo,exitflag,output, Pd, slope_diesel, offset_diesel] = function_rollingoptimizer_minVariables_HLPriority(nSteps, step_size, ...
    renewable_av, renewable_curtail_cost, ...
    load_data_LoPty, load_data_HiPty, load_curtail_cost_LoPty, load_curtail_cost_HiPty, ...
    fuel_consumption_function, fuel_price, pDiesel, maintenance_diesel, ...
    PinvPMax,PinvNMax, eta_inv, ...
    PbattPMax, PbattNMax, Ebmax, Ebmin, eta_batt, Ebin, Ebobj, squilibrium_cost, ...
    Tmax, Tin, x0, cplex_options);
end
toc
exitflag

concatPower = tril(ones(nSteps));

Pd = x(0*nSteps     +(1:nSteps));
Fd = x(1*nSteps     +(1:nSteps));
PinvP = x(2*nSteps     +(1:nSteps)); PinvP = PinvP(:);
PinvN = x(3*nSteps +(1:nSteps)); PinvN = PinvN(:);
Pinv = PinvP - PinvN;
PbP = x(4*nSteps   +(1:nSteps)); PbP = PbP(:);
PbN = x(5*nSteps   +(1:nSteps)); PbN = PbN(:);
Pb = PbP-PbN;
Prc = x(6*nSteps   +(1:nSteps));
PlcLo = x(7*nSteps   +(1:nSteps));
PlcHi = x(8*nSteps   +(1:nSteps));
DEb = x(9*nSteps   +1);
zd = x(9*nSteps   +1 + (1:nSteps));
zi = x(10*nSteps + 1 + (1:nSteps));
zb = x(11*nSteps + 1 + (1:nSteps));

Ebatt = Ebin - concatPower*PbP/eta_batt + concatPower*PbN*eta_batt;

mat_D_P = zeros(nSteps, nD*nSteps);
mat_D_Z = zeros(nSteps, nD*nSteps);

Tdiesel = Tin - concatPower*Fd;

figure
subplot(2,1,1);
plot(load_data_LoPty+load_data_HiPty, 'k');
hold on;
plot(load_data_HiPty, 'k--');
plot(Pinv + Pd, 'b');
plot(Pinv, 'g');
plot(Pd, 'c');
plot(PlcLo+PlcHi, 'r');
plot(PlcHi, 'r--');

yyaxis right
hold on;
plot(Tdiesel);
hold off;
legend('Load request', 'Load request (High Priority)', 'Production', 'Inverter', 'Diesel', 'Load curtailment', 'Load curtailment (High Priority)', 'Tank');

subplot(2,1,2)
plot(Ppv, 'g');
hold on;
plot(Ppv-Prc, 'k');
plot(Ppv-Prc + Pb - PinvP/eta_inv + PinvN*eta_inv, 'r');
plot(Pb, 'b');
plot(- PinvP/eta_inv + PinvN*eta_inv, 'c');
yyaxis right
plot(Ebatt);
hold off;
legend('PV availability', 'PV prod', 'DC balance', 'Battery power', 'Inverter', 'Battery energy');

figure
subplot(2,1,1)
plot(Pinv + Pb, 'k')
hold on
plot(Pinv, '--y')
plot(Ppv, 'g')
plot(Ppv-Prc, 'b')
plot(Pb, 'm');
yyaxis right
plot(Ebatt);
hold off;
legend('Pinv + Pb', 'Inverter', 'PV availability', 'PV production', 'Battery power', 'Battery energy');

subplot(2,1,2)
bar([zd, zi, zb]);
legend('Diesel status', 'Inverter status (positive: supplying)', 'Battery status (positive: supplying)', 'Battery saturate?', 'Inverter saturate?', 'Renewable curtailment')

%calculation of the fuel expense
fuel_expense = sum(Fd) * fuel_price;

%maintenance cost
maintenance_expense = sum(maintenance_diesel*zd);

%squilibrium expense
squilibrium_expense = DEb * squilibrium_cost;

%load curtailment expenses
load_curt_expense = sum(PlcLo * load_curtail_cost_LoPty + PlcHi * load_curtail_cost_HiPty);

%Cost renewable curtailment
renewable_curt_expense = sum(renewable_curtail_cost(:).*Prc);


renewable_curt_expense+fuel_expense+maintenance_expense+squilibrium_expense+load_curt_expense
fobiettivo