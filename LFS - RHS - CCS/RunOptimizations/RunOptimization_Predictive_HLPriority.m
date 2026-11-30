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

do_predictive_PSO = 0;  %0: load following, 1: rolling-horizon
do_predictive_FMINCON = 0;  %0: load following, 1: rolling-horizon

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
squilibrium_cost = fuel_cost_function(end) * fuel_consumption_function(end, 2); % value used in the rolling-horizon methodology + diesel_maintenance_cost;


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

%Forecast setup

nYearDays = 365;  % number of representative days of each year

%load forecast
nStepsForecast = 24;  % hours of forecast in case of rolling horizon
step_size = 1;  % [h] time resolution in the rolling horizon
load_pu_forecast_std_init = 5/100;  % [%] per unit standard deviation of the first hour to forecast
load_pu_forecast_std_end = 15/100;  % [%] per unit standard deviation of the last hour to forecast

load_pu_forecast_std = linspace(load_pu_forecast_std_init, load_pu_forecast_std_end, nStepsForecast)';  % [%] per unit standard deviation of the load by hour of forecast

%renewable forecast
renewable_pu_forecast_std_init = 5/100;  % [%] per unit standard deviation of the first hour to forecast
renewable_pu_forecast_std_end = 15/100;  % [%] per unit standard deviation of the last hour to forecast
renewable_curtail_cost = 0*linspace(0.05, 0, nStepsForecast);  %  curtailment cost by forecasting period

renewable_pu_forecast_std = linspace(renewable_pu_forecast_std_init, renewable_pu_forecast_std_end, nStepsForecast)'; % [%] per unit standard deviation of the PV by hour of forecast

nHoursUpdate = 6;  % number of timesteps after which a rolling horizon method is repeated

%number of simulations for each year (>1 means stochastic method)
nCycles = 1;

%Parallel computing setup
nThreads = 1;  % number of parallel threads

%cplex options
cplex_options = cplexoptimset('cplex');  % initialize CPLEX parameters.
% if errors about cplex optimset not found or similar occur: if interested in load following only or if interested in testing the software: first put cplex_options = struct();
% when rolling horizon needed, then verify the installation of CPLEX and be sure to have added the matlab include path in matlab by using "Set Path" from the main page
cplex_options.threads = 4;  % number of threads of the CPLEX solver
cplex_options.parallel = -1;  %opportunistic parallel search: less syncronization among threads but solution less repeatible
cplex_options.output.clonelog = -1;
cplex_options.mip.tolerances.mipgap = 0.01; % set tolerance of the solver (verify)
cplex_options.mip.tolerances.absmipgap = 0.01; % set absolute tolerance of the solver (verify)

%% start computations

% create threads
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

% initialize the vectors used to store the info on the PV production data
PVProduction_pu = cell(nCycles, 1);
PVProduction_pu_forecast = cell(nCycles, 1);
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

% used to store the seed to draw random values of the fuel procurement strategy
seedsPDF = cell(nCycles, 1);

stepDays = floor(365/nYearDays);

toc(timeBegin)

%initialization of the PV production and load
for s_id = 1:nCycles
    % initialize temporary variables
    PVProduction_pu_forecast_temp = zeros(nYearDays*24, nStepsForecast);
    load_forecast_LoPty_temp = zeros(nYearDays*24, nStepsForecast);
    load_forecast_HiPty_temp = zeros(nYearDays*24, nStepsForecast);
    load_data_LoPty_temp = zeros(nYearDays*24, 1);
    load_data_HiPty_temp = zeros(nYearDays*24, 1);
    PVProduction_pu{s_id} = zeros(nYearDays*24, 1);
    
    % set the seed to generate random values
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
    % assure the numbers are >= 0
    load_data_LoPty{s_id} = load_data_LoPty{s_id}.*(load_data_LoPty{s_id} >= 0);
    load_data_HiPty{s_id} = load_data_HiPty{s_id}.*(load_data_HiPty{s_id} >= 0);

    %generate the forecast values for both load and renewable production
    for h_year = 1:(nYearDays*24)
        if h_year <= (nYearDays-1)*24+1
            PVProduction_pu_forecast_temp(h_year, :) = PVProduction_pu{s_id}(h_year + (0:nStepsForecast-1)).*(1 + normrnd(0, renewable_pu_forecast_std(:)));
            load_forecast_LoPty_temp(h_year, :) = load_data_LoPty{s_id}(h_year + (0:nStepsForecast-1)).*(1 + normrnd(0,load_pu_forecast_std(:)));
            load_forecast_HiPty_temp(h_year, :) = load_data_HiPty{s_id}(h_year + (0:nStepsForecast-1)).*(1 + normrnd(0,load_pu_forecast_std(:)));
        else
            PVProduction_pu_forecast_temp(h_year, :) = [PVProduction_pu{s_id}(h_year + (0:(nYearDays*24-h_year))).*(1 + normrnd(0, renewable_pu_forecast_std(1:(nYearDays*24-h_year+1)))); zeros(24 - (nYearDays*24-h_year+1), 1)];
            load_forecast_LoPty_temp(h_year, :) = [load_data_LoPty{s_id}(h_year + (0:(nYearDays*24-h_year))).*(1 + normrnd(0,load_pu_forecast_std(1:(nYearDays*24-h_year+1)))); zeros(24 - (nYearDays*24-h_year+1), 1)];
            load_forecast_HiPty_temp(h_year, :) = [load_data_HiPty{s_id}(h_year + (0:(nYearDays*24-h_year))).*(1 + normrnd(0,load_pu_forecast_std(1:(nYearDays*24-h_year+1)))); zeros(24 - (nYearDays*24-h_year+1), 1)];
        end
    end
    % assure the numbers are >= 0
    PVProduction_pu_forecast_temp = PVProduction_pu_forecast_temp.*(PVProduction_pu_forecast_temp >= 0);
    load_forecast_LoPty_temp = load_forecast_LoPty_temp.*(load_forecast_LoPty_temp >= 0);
    load_forecast_HiPty_temp = load_forecast_HiPty_temp.*(load_forecast_HiPty_temp >= 0);
    
    % store the temporary variables
   	PVProduction_pu_forecast{s_id} = PVProduction_pu_forecast_temp;
    load_forecast_LoPty{s_id} = load_forecast_LoPty_temp;
    load_forecast_HiPty{s_id} = load_forecast_HiPty_temp;
end

clear PVProduction_pu_forecast_temp load_forecast_temp tempPVProduction_year


% x = [battery_size, inverter_size, tank_size, generator_capacity, PV_capacity]

% initialize functions to be optimized
optFun_PSO = @(x) function_simulation_repeated_Predictive_HLPriority(do_predictive_PSO, discount_rate, project_lifetime, step_size, ...
    nStepsForecast, load_forecast_LoPty, load_forecast_HiPty, PVProduction_pu_forecast, nHoursUpdate, ...
    load_data_LoPty, load_data_HiPty, load_curtailment_cost_LoPty, load_curtailment_cost_HiPty, ...
    x(1), PV_lifetime, PV_capital_cost, PV_maintenance_cost, PVProduction_pu, renewable_curtail_cost, ...
    x(2), battery_lifetime, battery_capital_cost, battery_maintenance_cost, battery_max_SOC, battery_min_SOC, battery_max_C, battery_efficiency, battery_initial_SOC, SOC_intervals, squilibrium_cost, ...
    x(3), DCDC_lifetime, DCDC_capital_cost, DCDC_maintenance_cost, DCDC_efficiency, ...
    x(4), inverter_lifetime, inverter_capital_cost, inverter_maintenance_cost, inverter_efficiency, ...
    x(5), generator_lifetime, generator_capital_cost, fuel_consumption_function, fuel_cost_function, diesel_maintenance_cost, ...
    x(6), tank_lifetime, tank_capital_cost, tank_maintenance_cost, tank_initial_level, level_procurement_signal, tank_procurement_volume, tank_procurement_pdf, seedsPDF, ...
	0, cplex_options);

optFun_FMINCON = @(x) function_simulation_repeated_Predictive_HLPriority(do_predictive_FMINCON, discount_rate, project_lifetime, step_size, ...
    nStepsForecast, load_forecast_LoPty, load_forecast_HiPty, PVProduction_pu_forecast, nHoursUpdate, ...
    load_data_LoPty, load_data_HiPty, load_curtailment_cost_LoPty, load_curtailment_cost_HiPty, ...
    x(1), PV_lifetime, PV_capital_cost, PV_maintenance_cost, PVProduction_pu, renewable_curtail_cost, ...
    x(2), battery_lifetime, battery_capital_cost, battery_maintenance_cost, battery_max_SOC, battery_min_SOC, battery_max_C, battery_efficiency, battery_initial_SOC, SOC_intervals, squilibrium_cost, ...
    x(3), DCDC_lifetime, DCDC_capital_cost, DCDC_maintenance_cost, DCDC_efficiency, ...
    x(4), inverter_lifetime, inverter_capital_cost, inverter_maintenance_cost, inverter_efficiency, ...
    x(5), generator_lifetime, generator_capital_cost, fuel_consumption_function, fuel_cost_function, diesel_maintenance_cost, ...
    x(6), tank_lifetime, tank_capital_cost, tank_maintenance_cost, tank_initial_level, level_procurement_signal, tank_procurement_volume, tank_procurement_pdf, seedsPDF, ...
	0, cplex_options);

options_PSO = optimoptions('particleswarm', 'FunctionTolerance', 1e-3, 'MaxStallIterations', 20, 'Display', 'off', 'UseParallel', (nThreads > 1), 'UseVectorized', false);
options_MINCON = optimoptions('fmincon', 'FunctionTolerance', 1e-3, 'Display', 'off', 'UseParallel', (nThreads > 1));

%      PV,  Batt, DCDC, Inv, gen, tank
% x = [500, 100, 80, 1000, 20, 180];

% n variables to be optimized
nvars = 6;
% lower bound of the variables to be optimized
lower_bound = [10, 10, 10, 0, 0, 0];
% upper bound of the variables to be optimized
upper_bound = [600, 180, 100, 1500, 40, 2200];

startPSO = toc(timeBegin); % store initial time
[x_PSO,fval_PSO,exitflag,outputm, history] = PSO_optimization(optFun_PSO, nvars, lower_bound, upper_bound, options_PSO); % execute optimization
x_PSO
fval_PSO

% % execute optimization using FMINCON method (optional)
% [x,fval,decade] = FMINCON_optimization(optFun_FMINCON, x_PSO, lower_bound, upper_bound, options_MINCON);
% totalTime = toc(timeBegin)
% x
% fval


% simulate the results and store main outputs
[ avg_totalNPC, std_totalNPC, CoE, total_NPC, CF, Cost, costs_oem, inSiteFuelPrice, pInverter, pDiesel, dieselCommit, pBattery, Ebatt, fuelConsumption, levelTank, CurtLoad_LoPty, CurtLoad_HiPty, ...
    CurtRen, refueling_hour_requested, refueling_hour_occurred, PVProduction, load_data_LoPty, load_data_HiPty, battery_rainflow, ...
    batteryRainFlowTurningPoints, battery_n_cycles, battery_deepth_cycles, cyclesMap ] = ...
        function_simulation_repeated_Predictive_HLPriority(do_predictive_FMINCON, discount_rate, project_lifetime, step_size, ...
            nStepsForecast, load_forecast_LoPty, load_forecast_HiPty, PVProduction_pu_forecast, nHoursUpdate, ...
            load_data_LoPty, load_data_HiPty, load_curtailment_cost_LoPty, load_curtailment_cost_HiPty, ...
            x(1), PV_lifetime, PV_capital_cost, PV_maintenance_cost, PVProduction_pu, renewable_curtail_cost, ...
            x(2), battery_lifetime, battery_capital_cost, battery_maintenance_cost, battery_max_SOC, battery_min_SOC, battery_max_C, battery_efficiency, battery_initial_SOC, SOC_intervals, squilibrium_cost, ...
            x(3), DCDC_lifetime, DCDC_capital_cost, DCDC_maintenance_cost, DCDC_efficiency, ...
            x(4), inverter_lifetime, inverter_capital_cost, inverter_maintenance_cost, inverter_efficiency, ...
            x(5), generator_lifetime, generator_capital_cost, fuel_consumption_function, fuel_cost_function, diesel_maintenance_cost, ...
            x(6), tank_lifetime, tank_capital_cost, tank_maintenance_cost, tank_initial_level, level_procurement_signal, tank_procurement_volume, tank_procurement_pdf, seedsPDF, ...
            1, cplex_options);
    
cell2mat(CoE)

CoE_mean = mean(cell2mat(CoE))


% calculate outcomes 
total_load = sum(cell2mat(load_data_LoPty) + cell2mat(load_data_HiPty))  % total demand
pInvT = reshape(cell2mat(pInverter), [], 1);  % inverter dispatch
pBattT = reshape(cell2mat(pBattery), [], 1);  % battery dispatch
lossesInv = (sum(pInvT(pInvT >= 0)*(1/inverter_efficiency-1)) + sum(abs(pInvT(pInvT < 0))*(1-inverter_efficiency)));  % losses of the inverter
lossesBatt = (sum(pBattT(pBattT >= 0)*(1/battery_efficiency/DCDC_efficiency-1)) + sum(abs(pBattT(pBattT < 0))*(1-battery_efficiency*DCDC_efficiency)));  % losses of the battery
deltaBatt = 0;  % initialize variable: at the end of the following loop deltaBatt will contain the total energy imbalance between the initial and final time step of the simulations
for i=1:nCycles
    deltaBatt = deltaBatt + (Ebatt{i} (end) - battery_initial_SOC * x(2));
end
total_load_losses = total_load + lossesInv + lossesBatt + deltaBatt; % total demand including losses and battery difference
fuel_consumption = sum(cell2mat(fuelConsumption))  % fuel consumption [l]

total_load_supplied = sum(cell2mat(load_data_LoPty) + cell2mat(load_data_HiPty) - cell2mat(CurtLoad_LoPty) - cell2mat(CurtLoad_HiPty))  % net met demand
total_renewable_supplied = sum(cell2mat(PVProduction) - cell2mat(CurtRen))  % total renewable exploited

load_ratio_supplied_LoPty = sum(cell2mat(CurtLoad_LoPty))/sum(cell2mat(load_data_LoPty))  % low priority load curtailment ratio
load_ratio_supplied_HiPty = sum(cell2mat(CurtLoad_HiPty))/sum(cell2mat(load_data_HiPty))  % high priority load curtailment ratio
curtail_ratio = sum(cell2mat(CurtLoad_LoPty) + cell2mat(CurtLoad_HiPty))/total_load_losses
renewable_ratio = total_renewable_supplied/total_load_losses  % exploited renewable production versus total load ratio
renewable_av_ratio = sum(cell2mat(PVProduction))/total_load_losses  % available renewable production versus total load ratio
diesel_ratio = sum(cell2mat(pDiesel))/total_load_losses  % fraction of load supplied by the diesel

curtail_ratio + renewable_ratio + diesel_ratio  % this number should be 1: energy balance

load_tot_supplied_LoPty = sum(cell2mat(CurtLoad_LoPty))
load_tot_supplied_HiPty = sum(cell2mat(CurtLoad_HiPty))
curtail_tot = sum(cell2mat(CurtLoad_LoPty) + cell2mat(CurtLoad_HiPty))
renewable_tot = total_renewable_supplied
renewable_av_tot = sum(cell2mat(PVProduction))
diesel_tot = sum(cell2mat(pDiesel))

curtail_tot + renewable_tot + diesel_tot - total_load_losses  % this number should be 0: energy balance


% plot the scenario id
id = 1;

figure

subplot(2,1,1)
plot(load_data_LoPty{id} + load_data_HiPty{id}, 'y')
hold on;
plot(load_data_HiPty{id}, 'y--')
plot(pDiesel{id}, 'k');
plot(dieselCommit{id}(:, 1), '--c');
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
legend('Load', 'High priority load', 'Diesel', 'Diesel commitment', 'PVProduction', 'Inverter', 'Load curtailment', 'Load curtailment (High Priority)', 'Generation', 'Level Tank')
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
