close all

%% add paths usefull for the computation
addpath ..
addpath ../CalculateIrradiancePhotovoltaic
addpath ../AverageTemp
addpath ../RollingOptimizer
addpath ../functions_simulations

%% loading data for the solar availability
load('GrahamModel.mat');
load('TempData.mat');
load('LoadAnalysis.mat'); % reads profiloMedio and stdProfiloMedio, respectively the average hourly load and its standard deviation for a typical day

tic

%% data setup

% set the design of the system to test
%    PV,    Batt, DCDC, Inv, Gen, Tank
x_sim = [122.900038873727  179.611747963670 37.6872875745776 52.0593439638223 22.4111718811177 2194.05749179517];

%discount rate
discount_rate = 8/100;  % [-] discount rate
project_lifetime = 15;  % [y] project lifetime


dieselSetPoint_CC = 1;  % [pu] per unit working point of the generator when turned on by the CC strategy
startSOC_CC = 0.2;  % [pu] initial threshold of SOC when the generator is turned on
finalSOC_CC = 0.4;  % [pu] threshold of SOC when the generator is turned off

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


%% start computations

toc

% initialize PV production vector
PVProduction_pu = zeros(nYearDays*24, 1);

stepDays = floor(365/nYearDays);

% calculate PV production vector
[PVProduction_pu_pre, moduleTemperature, ambientTemperature, yearTiltedIrradiance, yearGlobalIrradiance, yearDiffuseIrradiance, yearBeamIrradiance, ...
    fraction_diffuse, kt_hourly, Kt_daily, Kt_monthly ] = ...
    function_getYearPVProduction(1, std_profiles_ambient_temperatures, derating_factor, derating_temperature_slope, T_noct, efficiency_mppt, monthly_irradiance_values, ...
    latitude, longitude, time_zone, surfaceSlope, surfaceAzimuth);

% reduce the vector to the desired number of days
for d_year = 1:nYearDays
    PVProduction_pu((d_year-1)*24 + (1:24), 1) = PVProduction_pu_pre((d_year-1)*stepDays*24 + (1:24), 1);
end

% initialize load vectors
load_data_LoPty = zeros(nYearDays*24, 1);
load_data_HiPty = zeros(nYearDays*24, 1);
for d = 1:nYearDays
    tot_load = normrnd(profiloMedio, 2*stdProfiloMedio);
    load_data_HiPty((1:24) + (d-1)*24, 1) = tot_load * load_ratio_HiLoPty;
    load_data_LoPty((1:24) + (d-1)*24, 1) = tot_load * (1 - load_ratio_HiLoPty);
end
load_data_LoPty = load_data_LoPty.*(load_data_LoPty >= 0);
load_data_HiPty = load_data_HiPty.*(load_data_HiPty >= 0);

toc

% run the simulation
[ total_NPC, CoE, CF, Cost, costs_oem, inSiteFuelPrice, pInverter, pDiesel, pBattery, Ebatt, fuelConsumption, levelTank, CurtLoad_LoPty, CurtLoad_HiPty, ...
    CurtRen, refueling_hour_requested, refueling_hour_occurred, PVProduction, load_data_LoPty, load_data_HiPty, battery_rainflow, ...
    batteryRainFlowTurningPoints, battery_n_cycles, battery_deepth_cycles, cyclesMap ] = ...
    ...
    function_simulateYearCost_CycleChargingHLPriority_Simplified(discount_rate, project_lifetime, ...
        dieselSetPoint_CC, startSOC_CC, finalSOC_CC, ...
        load_data_LoPty, load_data_HiPty, load_curtailment_cost_LoPty, load_curtailment_cost_HiPty, ...
        x_sim(1), PV_lifetime, PV_capital_cost, PV_maintenance_cost, PVProduction_pu, ...
        x_sim(2), battery_lifetime, battery_capital_cost, battery_maintenance_cost, battery_max_SOC, battery_min_SOC, battery_max_C, battery_efficiency, battery_initial_SOC, SOC_intervals, ...
        x_sim(3), DCDC_lifetime, DCDC_capital_cost, DCDC_maintenance_cost, DCDC_efficiency, ...
        x_sim(4), inverter_lifetime, inverter_capital_cost, inverter_maintenance_cost, inverter_efficiency, ...
        x_sim(5), generator_lifetime, generator_capital_cost, fuel_consumption_function, fuel_cost_function, diesel_maintenance_cost, ...
        x_sim(6), tank_lifetime, tank_capital_cost, tank_maintenance_cost, tank_initial_level, level_procurement_signal, tank_procurement_volume, tank_procurement_pdf, ...
        1);
total_NPC

toc

% plot the results

figure

subplot(2,1,1)
plot(load_data_LoPty + load_data_HiPty, 'y')
hold on;
plot(load_data_HiPty, 'y--')
plot(pDiesel, 'k');
plot(PVProduction, 'g');
plot(pInverter, 'b')
plot(CurtLoad_LoPty + CurtLoad_HiPty, 'r');
plot(CurtLoad_HiPty, 'r--');
plot(pDiesel+pInverter, 'm')

yyaxis right
plot(levelTank, '--k');
ylabel('Level (l)')

yyaxis left
hold off
legend('Load', 'High priority load', 'Diesel', 'PVProduction', 'Inverter', 'Load curtailment', 'Load curtailment (High Priority)', 'Generation', 'Level Tank')
xlabel('Hour of the year')
ylabel('Power (kW)')

subplot(2,1,2)
plot(PVProduction, 'k');
hold on
plot(pBattery, 'b')
plot(pInverter, 'g')
plot(CurtRen, 'r')
plot(pBattery + PVProduction - CurtRen, 'm')

yyaxis right
plot(Ebatt, '--b')
ylabel('Level of the battery (kWh)');
yyaxis left

legend('PV availability', 'Battery', 'Inverter', 'Renewable curtailment', 'PV production and battery', 'Battery level')
xlabel('Hour of the year')
ylabel('Power (kW)')


CoE_mean = mean(CoE)

total_load_supplied = sum(load_data_LoPty + load_data_HiPty)
lossesInv = sum(pInverter(pInverter >= 0))*(1/inverter_efficiency-1) + sum(abs(pInverter(pInverter < 0)))*(1-inverter_efficiency);
lossesBatt = sum(pBattery(pBattery >= 0))*(1/battery_efficiency/DCDC_efficiency-1) + sum(abs(pBattery(pBattery < 0)))*(1-battery_efficiency*DCDC_efficiency);
deltaBatt = Ebatt(end) - battery_initial_SOC * x_sim(2);

total_load_losses = total_load_supplied + lossesInv + lossesBatt + deltaBatt;
fuel_consumption = sum(fuelConsumption)

load_ratio_supplied_LoPty = sum(CurtLoad_LoPty)/sum(load_data_LoPty)
load_ratio_supplied_HiPty = sum(CurtLoad_HiPty)/sum(load_data_HiPty)
total_renewable_supplied = sum(PVProduction - CurtRen)

curtail_ratio_LoPty = sum(CurtLoad_LoPty)/total_load_losses
curtail_ratio_HiPty = sum(CurtLoad_HiPty)/total_load_losses
renewable_ratio = total_renewable_supplied/total_load_losses
renewable_av_ratio = sum(PVProduction)/total_load_losses
diesel_ratio = sum(pDiesel)/total_load_losses

curtail_ratio_LoPty + curtail_ratio_HiPty + renewable_ratio + diesel_ratio
(1 - (curtail_ratio_LoPty + curtail_ratio_HiPty + renewable_ratio + diesel_ratio)) * total_load_losses
