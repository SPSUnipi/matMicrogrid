%% add paths usefull for the computation
close all

%% add paths usefull for the computation
addpath ../LoadData
addpath ../Auxiliary
addpath ../CalculateIrradiancePhotovoltaic
addpath ../AverageTemp
addpath ../RollingOptimizer
addpath ../functions_simulations
addpath ../OptimizationFunctions

%% loading data for the solar availability
load('GrahamModel.mat');
load('TempData.mat');
load('LoadAnalysis.mat'); % reads profiloMedio and stdProfiloMedio, respectively the average hourly load and its standard deviation for a typical day

close all

dbstop if error

timeBegin = tic;

%% data setup
%discount rate
discount_rate = 8/100;  % [-] discount rate
project_lifetime = 15;  % [y] project lifetime


dieselSetPoint_CC = 1;  % [pu] per unit working point of the generator when turned on by the CC strategy
startSOC_CC = 0.2;  % [pu] initial threshold of SOC when the generator is turned on
% finalSOC_CC = 0.4;  % [pu] threshold of SOC when the generator is turned off

%load setup

load_curtailment_cost_LoPty = 0.5; %$/kWh of load curtailment low priority load
load_curtailment_cost_HiPty = 1; %$/kWh of load curtailment high priority load
load_ratio_HiLoPty = 0.2; %Fraction of high priority (0: no high priority load, 1: only high priority load)

%tank setup
tank_lifetime = 15; % Lifetime of the fuel tank
% tank costs in the formula: tank costs = C0 * (1 + V/V0)^gamma, where C0 is the first element of the vector, V0 is the second element and gamma is the third element
% C0 is in €/l
tank_capital_cost = [52.18, 1, 0.4525]; %prices from https://www.fueltankshop.co.uk/diesel/generator-tanks/c62
tank_maintenance_cost = 0.15; % [€/l] annual specific maintenance cost of the fuel tank
tank_initial_level = 0.5; % [-] Initial fuel level at the beginning of the simulation in pu of the tank capacity
level_procurement_signal = 0.2;  % [-] Level of the fuel tank that triggers the request for a refilling in per unit of the tank capacity
tank_procurement_volume = 0.8;  % [-] Quantity delivered to refill the fuel tank in pu of the tank capacity

%calculating weibull parameters for the diesel procurement
% this script is used to initialize the parameters l_value and k_value that characterize the weibul representing the delivery time of the tank refilling
fitWeibullCost 

tank_procurement_pdf = [14*24, 4*24, l_value, k_value];  % vector specifying the distribution of the tank fuel procurement:
% the first number specifies the number of days corresponding to the probability that the procurement has been completed, as specified in WeibulCost (default: 90%)
% the second number specifies the minimum number of days needed for any refuelling
% l_value and k_value are the Weibul parameters that describe the weibul, as specified in the fitWeibul function
fuel_cost_function = [0 0.9]; %the first number is a fixed cost per fuel transport [not well tested], the second is the fuel price in [€/l]

%diesel generator setup
generator_lifetime = 120000;  % [h] lifetime of the generator in operating hours
% generators costs in the formula: tank costs = C0 * (1 + V/V0)^gamma, where C0 is the first element of the vector, V0 is the second element and gamma is the third element
% C0 is in €/kW
% V0 is in kW
generator_capital_cost = [1000*1.013, 1, 0.7975];
% vector where the first column specifies a per unit working point of the generator and the second column specifies its corresponding specific fuel consumption in l/kWh
% the vector shall be ordered by the first column (increasing direction) and the first row specifies the minimum working point of the generator.
fuel_consumption_function = [0.100000000000000 0.899649840000000;0.500000000000000 0.339867717000000;0.750000000000000 0.306547353000000;1 0.304881335000000]; %[0.100000000000000 0.712222790000000;0.500000000000000 0.362358963000000;0.750000000000000 0.316543462000000;1 0.299883280000000]; %[0.1 0.018742705; 0.5	0.093713525; 0.75	0.140570288; 1	0.18742705]; 
    %data from http://www.dieselserviceandsupply.com/Diesel_Fuel_Consumption.aspx and 
    %analysed with file AnalisiDieselEfficiency.xlxs. Choosen 20kW as reference
diesel_maintenance_cost = 0.05; % [€/kW/h] maintenance cost of the generator in €/kW/h in per unit of the size of the generator and per working hour


%battery setup
battery_lifetime = 3000; % battery lifetime in cycles

battery_maintenance_cost = 3; % [€/kWh] battery annual maintenance costs in €/kWh per unit of installed battery
battery_min_SOC= 0.2;  % [-] min SOC (pu)
battery_max_SOC = 1;  % [-] max SOC (pu)
battery_max_C = 0.5;  % [-]  max C-rate (pu)
% battery costs in the formula: tank costs = C0 * (1 + V/V0)^gamma, where C0 is the first element of the vector, V0 is the second element and gamma is the third element
% C0 is in €/kWh
% V0 is in kWh
battery_capital_cost = [350 * 100 100 1];%0.9]; %$/kWh
battery_efficiency = 0.98; % roundtrip efficiency of the battery
battery_initial_SOC = 0.5;  % initial SOC of the battery in pu of the installed capacity
SOC_intervals=24;  % NOT USED: [internally used for the rainflow algorithm that is however not used]

%inverter setup
inverter_lifetime = 15; % [y] lifetime of the inverter in years
% inverter costs in the formula: tank costs = C0 * (1 + V/V0)^gamma, where C0 is the first element of the vector, V0 is the second element and gamma is the third element
% C0 is in €/kW
% V0 is in kW
inverter_capital_cost = [1000*1.887, 1, 0.5009]; %$/kW
inverter_maintenance_cost = 2;  % [€/kW] inverter annual maintenance costs in €/kW per unit of installed inverter
inverter_efficiency = 0.96;  % [-] inverter efficiency

%DCDC setup
DCDC_lifetime = 15;  % [y] lifetime of the inverter in years
% DCDC costs in the formula: tank costs = C0 * (1 + V/V0)^gamma, where C0 is the first element of the vector, V0 is the second element and gamma is the third element
% C0 is in €/kW
% V0 is in kW
DCDC_capital_cost = [2/3*inverter_capital_cost(1), inverter_capital_cost(2), inverter_capital_cost(3)];
DCDC_maintenance_cost = inverter_maintenance_cost;  % [€/kW] DCDC annual maintenance costs in €/kW per unit of installed DCDC
DCDC_efficiency = 0.99;  % [-] DCDC efficiency


%ambient temperature setup and PV module parameters. PV parameters from datasheet http://www.astronergy.com/attch/product/1285579586_DahI6QjgJg.pdf
std_profiles_ambient_temperatures = standardTemperatureMonthly;
derating_factor = 0.9;
derating_temperature_slope = -0.27; % (%/°C) loss of efficiency due to the temperature
T_noct = 43;
efficiency_mppt = 0.13; %evaluated by Pmax (130Wp)/1000 (irradiance at STC)

%PV plant price http://www.langfordpower.com/price-list-stock-availablity
%PV plant capacity and data for the synthetic generation of hourly irradiance
PV_lifetime = 25;  % lifetime of the PV in years
PV_capital_cost = [800, 1, 1];
% PV costs in the formula: PV costs = C0 * (1 + V/V0)^gamma, where C0 is the first element of the vector, V0 is the second element and gamma is the third element
% C0 is in €/kW
% V0 is in kW
PV_maintenance_cost = 16;  % [€/kW] Maintenance cost of the PV
monthly_irradiance_values = mean(monthlyData);  % monthly irradiance values
latitude = 1.01; %site: Soroti, Uganda
longitude = 35; %site: Soroti, Uganda
time_zone = 3; %site: Soroti, Uganda
surfaceSlope = 0;  % [degrees] slope of the panel
surfaceAzimuth = 0;  % [degrees] azimuth

nYearDays = 365;  % number of representative days of each year

%number of simulations for each year
nCycles = 1;

%Parallel computing setup
nThreads = 3;

%% start computations

if nThreads > 1
    p = gcp('nocreate');
    if isempty(p)
        parpool(nThreads);
    elseif p.NumWorkers ~= nThreads
        delete(p);
        parpool(nThreads);
    end
else
    delete(gcp('nocreate'));
end

pause(1);

PVProduction_pu = cell(nCycles, 1);
kt_hourly = cell(nCycles, 1);
Kt_daily = cell(nCycles, 1);
Kt_monthly = cell(nCycles, 1);
yearTiltedIrradiance = cell(nCycles, 1);
yearGlobalIrradiance = cell(nCycles, 1);
yearDiffuseIrradiance = cell(nCycles, 1);
yearBeamIrradiance = cell(nCycles, 1);
load_data_LoPty = cell(nCycles, 1);
load_data_HiPty = cell(nCycles, 1);
load_forecast_LoPty = cell(nCycles, 1);
load_forecast_HiPty = cell(nCycles, 1);
moduleTemperature = cell(nCycles, 1);
ambientTemperature = cell(nCycles, 1);

seedsPDF = cell(nCycles, 1);

stepDays = floor(365/nYearDays);

toc(timeBegin)

%initialization of the PV production and load

for s_id = 1:nCycles
    load_data_LoPty_temp = zeros(nYearDays*24, 1);
    load_data_HiPty_temp = zeros(nYearDays*24, 1);
    PVProduction_pu{s_id} = zeros(nYearDays*24, 1);
    
    seedsPDF{s_id} = rng('shuffle');
    pause(1);
    
    %extract PV profile for an year
    [tempPVProduction_year, moduleTemperature{s_id}, ambientTemperature{s_id}, yearTiltedIrradiance{s_id}, yearGlobalIrradiance{s_id}, yearDiffuseIrradiance{s_id}, yearBeamIrradiance{s_id}, ...
        fraction_diffuse, kt_hourly{s_id}, Kt_daily{s_id}, Kt_monthly{s_id} ] = ...
        function_getYearPVProduction(1, std_profiles_ambient_temperatures, derating_factor, derating_temperature_slope, T_noct, efficiency_mppt, monthly_irradiance_values, ...
        latitude, longitude, time_zone, surfaceSlope, surfaceAzimuth);
    
    %reduce the year to nYearDays days
    for d_year = 1:nYearDays
        PVProduction_pu{s_id}((d_year-1)*24 + (1:24), 1) = tempPVProduction_year((d_year-1)*stepDays*24 + (1:24), 1);
    end
    
    %generate the load profile for the nYearDays days
    load_data_LoPty{s_id} = zeros(nYearDays*24, 1);
    load_data_HiPty{s_id} = zeros(nYearDays*24, 1);
    for d = 1:nYearDays
        load_data_HiPty{s_id}((1:24) + (d-1)*24, 1) = load_ratio_HiLoPty * normrnd(profiloMedio, 2*stdProfiloMedio);
        load_data_LoPty{s_id}((1:24) + (d-1)*24, 1) = (1 - load_ratio_HiLoPty) * normrnd(profiloMedio, 2*stdProfiloMedio);
    end
    load_data_LoPty{s_id} = load_data_LoPty{s_id}.*(load_data_LoPty{s_id} >= 0);
    load_data_HiPty{s_id} = load_data_HiPty{s_id}.*(load_data_HiPty{s_id} >= 0);
end

clear PVProduction_pu_forecast_temp load_forecast_temp tempPVProduction_year


% x = [battery_size, inverter_size, tank_size, generator_capacity, PV_capacity]
optFun_PSO = @(x) function_simulation_repeated_CycleCharging_HLPriority(discount_rate, project_lifetime, ...
        dieselSetPoint_CC, startSOC_CC, x(7), ...
        load_data_LoPty, load_data_HiPty, load_curtailment_cost_LoPty, load_curtailment_cost_HiPty, ...
        x(1), PV_lifetime, PV_capital_cost, PV_maintenance_cost, PVProduction_pu, ...
        x(2), battery_lifetime, battery_capital_cost, battery_maintenance_cost, battery_max_SOC, battery_min_SOC, battery_max_C, battery_efficiency, battery_initial_SOC, SOC_intervals, ...
        x(3), DCDC_lifetime, DCDC_capital_cost, DCDC_maintenance_cost, DCDC_efficiency, ...
        x(4), inverter_lifetime, inverter_capital_cost, inverter_maintenance_cost, inverter_efficiency, ...
        x(5), generator_lifetime, generator_capital_cost, fuel_consumption_function, fuel_cost_function, diesel_maintenance_cost, ...
        x(6), tank_lifetime, tank_capital_cost, tank_maintenance_cost, tank_initial_level, level_procurement_signal, tank_procurement_volume, tank_procurement_pdf, seedsPDF, ...
        0);

x0=[500, 1000, 600, 75, 200];

options_PSO = optimoptions('particleswarm', 'FunctionTolerance', 1e-3, 'MaxStallIterations', 20, 'SwarmSize', 100, 'Display', 'off', 'UseParallel', (nThreads > 1), 'UseVectorized', false);
% x = [500, 100, 80, 1000, 20, 180];
nvars_CC = 7;
lower_bound_CC = [0, 0, 0, 0, 0, 0, 0];
upper_bound_CC = [600, 1000, 400, 1500, 80, 3200, battery_max_SOC];

startPSO = toc(timeBegin)
[x_PSO,fval_PSO,exitflag,outputm, history] = PSO_optimization(optFun_PSO, nvars_CC, lower_bound_CC, upper_bound_CC, options_PSO);
timePSO_CC = toc(timeBegin) - startPSO
x_PSO
fval_PSO

[ avg_totalNPC, std_totalNPC, CoE, total_NPC, CF, Cost, costs_oem, inSiteFuelPrice, pInverter, pDiesel, pBattery, Ebatt, fuelConsumption, levelTank, CurtLoad_LoPty, CurtLoad_HiPty, ...
    CurtRen, refueling_hour_requested, refueling_hour_occurred, PVProduction, load_data_LoPty, load_data_HiPty, battery_rainflow, ...
    batteryRainFlowTurningPoints, battery_n_cycles, battery_deepth_cycles, cyclesMap ] = ...
        function_simulation_repeated_CycleCharging_HLPriority(discount_rate, project_lifetime, ...
        dieselSetPoint_CC, startSOC_CC, x_PSO(7), ...
        load_data_LoPty, load_data_HiPty, load_curtailment_cost_LoPty, load_curtailment_cost_HiPty, ...
        x_PSO(1), PV_lifetime, PV_capital_cost, PV_maintenance_cost, PVProduction_pu, ...
        x_PSO(2), battery_lifetime, battery_capital_cost, battery_maintenance_cost, battery_max_SOC, battery_min_SOC, battery_max_C, battery_efficiency, battery_initial_SOC, SOC_intervals, ...
        x_PSO(3), DCDC_lifetime, DCDC_capital_cost, DCDC_maintenance_cost, DCDC_efficiency, ...
        x_PSO(4), inverter_lifetime, inverter_capital_cost, inverter_maintenance_cost, inverter_efficiency, ...
        x_PSO(5), generator_lifetime, generator_capital_cost, fuel_consumption_function, fuel_cost_function, diesel_maintenance_cost, ...
        x_PSO(6), tank_lifetime, tank_capital_cost, tank_maintenance_cost, tank_initial_level, level_procurement_signal, tank_procurement_volume, tank_procurement_pdf, seedsPDF, ...
        1);
    
cell2mat(CoE)

CoE_mean = mean(cell2mat(CoE))

total_load = sum(cell2mat(load_data_LoPty) + cell2mat(load_data_HiPty))
pInvT = reshape(cell2mat(pInverter), [], 1);
pBattT = reshape(cell2mat(pBattery), [], 1);
lossesInv = (sum(pInvT(pInvT >= 0)*(1/inverter_efficiency-1)) + sum(abs(pInvT(pInvT < 0))*(1-inverter_efficiency)));
lossesBatt = (sum(pBattT(pBattT >= 0)*(1/battery_efficiency/DCDC_efficiency-1)) + sum(abs(pBattT(pBattT < 0))*(1-battery_efficiency*DCDC_efficiency)));
deltaBatt = 0;
for i=1:nCycles
    deltaBatt = deltaBatt + (Ebatt{i} (end) - battery_initial_SOC * x_PSO(2));
end
total_load_losses = total_load + lossesInv + lossesBatt + deltaBatt;
fuel_consumption = sum(cell2mat(fuelConsumption))

total_load_supplied = sum(cell2mat(load_data_LoPty) + cell2mat(load_data_HiPty) - cell2mat(CurtLoad_LoPty) - cell2mat(CurtLoad_HiPty))
total_renewable_supplied = sum(cell2mat(PVProduction) - cell2mat(CurtRen))

load_ratio_supplied_LoPty = sum(cell2mat(CurtLoad_LoPty))/sum(cell2mat(load_data_LoPty))
load_ratio_supplied_HiPty = sum(cell2mat(CurtLoad_HiPty))/sum(cell2mat(load_data_HiPty))
curtail_ratio = sum(cell2mat(CurtLoad_LoPty) + cell2mat(CurtLoad_HiPty))/total_load_losses
renewable_ratio = total_renewable_supplied/total_load_losses
renewable_av_ratio = sum(cell2mat(PVProduction))/total_load_losses
diesel_ratio = sum(cell2mat(pDiesel))/total_load_losses

curtail_ratio + renewable_ratio + diesel_ratio

load_tot_supplied_LoPty = sum(cell2mat(CurtLoad_LoPty))
load_tot_supplied_HiPty = sum(cell2mat(CurtLoad_HiPty))
curtail_tot = sum(cell2mat(CurtLoad_LoPty) + cell2mat(CurtLoad_HiPty))
renewable_tot = total_renewable_supplied
renewable_av_tot = sum(cell2mat(PVProduction))
diesel_tot = sum(cell2mat(pDiesel))

curtail_tot + renewable_tot + diesel_tot - total_load_losses

id = 1;

figure

subplot(2,1,1)
plot(load_data_LoPty{id} + load_data_HiPty{id}, 'y')
hold on;
plot(load_data_HiPty{id}, 'y--')
plot(pDiesel{id}, 'k');
plot(PVProduction{id}, 'g');
plot(pInverter{id}, 'b')
plot(CurtLoad_LoPty{id} + CurtLoad_HiPty{id}, 'r');
plot(CurtLoad_HiPty{id}, 'r--');
plot(pDiesel{id}+pInverter{id}, 'm')

yyaxis right
plot(levelTank{id}, '--k');
ylabel('Level (l)')

yyaxis left
hold off
legend('Load', 'High priority load', 'Diesel', 'PVProduction', 'Inverter', 'Load curtailment', 'Load curtailment (High Priority)', 'Generation', 'Level Tank')
xlabel('Hour of the year')
ylabel('Power (kW)')

subplot(2,1,2)
plot(PVProduction{id}, 'k');
hold on
plot(pBattery{id}, 'b')
plot(pInverter{id}, 'g')
plot(CurtRen{id}, 'r')
plot(pBattery{id} + PVProduction{id} - CurtRen{id}, 'm')

yyaxis right
plot(Ebatt{id}, '--b')
ylabel('Level of the battery (kWh)');
yyaxis left

legend('PV availability', 'Battery', 'Inverter', 'Renewable curtailment', 'PV production and battery', 'Battery level')
xlabel('Hour of the year')
ylabel('Power (kW)')

%% Comparison to load following
close all;

step_size = 1;  % [h] time resolution in the rolling horizon
squilibrium_cost = fuel_cost_function(end) * fuel_consumption_function(end, 2); % value used in the rolling-horizon methodology + diesel_maintenance_cost;

optFun_LF_PSO = @(x) function_simulation_repeated_Predictive_HLPriority(0, discount_rate, project_lifetime, step_size, ...
    24, cell(nCycles, 1), cell(nCycles, 1), cell(nCycles, 1), 6, ...
    load_data_LoPty, load_data_HiPty, load_curtailment_cost_LoPty, load_curtailment_cost_HiPty, ...
    x(1), PV_lifetime, PV_capital_cost, PV_maintenance_cost, PVProduction_pu, zeros(24, 1), ...
    x(2), battery_lifetime, battery_capital_cost, battery_maintenance_cost, battery_max_SOC, battery_min_SOC, battery_max_C, battery_efficiency, battery_initial_SOC, SOC_intervals, squilibrium_cost, ...
    x(3), DCDC_lifetime, DCDC_capital_cost, DCDC_maintenance_cost, DCDC_efficiency, ...
    x(4), inverter_lifetime, inverter_capital_cost, inverter_maintenance_cost, inverter_efficiency, ...
    x(5), generator_lifetime, generator_capital_cost, fuel_consumption_function, fuel_cost_function, diesel_maintenance_cost, ...
    x(6), tank_lifetime, tank_capital_cost, tank_maintenance_cost, tank_initial_level, level_procurement_signal, tank_procurement_volume, tank_procurement_pdf, seedsPDF, ...
	0, struct());

nvars_LF = nvars_CC - 1;
lower_bound_LF = lower_bound_CC(1:nvars_LF);
upper_bound_LF = upper_bound_CC(1:nvars_LF);

startPSO_LF = toc(timeBegin)
[x_PSO_LF,fval_PSO_LF,exitflag_LF,outputm_LF, history_LF] = PSO_optimization(optFun_LF_PSO, nvars_LF, lower_bound_LF, upper_bound_LF, options_PSO);
endPSO_LF = toc(timeBegin) - startPSO_LF
x_PSO_LF
fval_PSO_LF

fvals = [fval_PSO; fval_PSO_LF]
x_opts = [x_PSO; [x_PSO_LF, 0]]
