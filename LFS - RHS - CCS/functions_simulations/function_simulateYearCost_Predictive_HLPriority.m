function [ total_NPC, CoE, CF, Cost, costs_oem, inSiteFuelPrice, pInverter, pDiesel, dieselCommit, pBattery, Ebatt, fuelConsumption, levelTank, CurtLoad_LoPty, CurtLoad_HiPty, ...
    CurtRen, refueling_hour_requested, refueling_hour_occurred, PVProduction, load_data_LoPty, load_data_HiPty, battery_rainflow, ...
    batteryRainFlowTurningPoints, battery_n_cycles, battery_deepth_cycles, cyclesMap ] = ...
    ...
    function_simulateYearCost_Predictive_HLPriority(do_predictive, discount_rate, project_lifetime, step_size, ...
    nStepsForecast, load_forecast_LoPty, load_forecast_HiPty, PVProduction_pu_forecast, nHoursUpdate, ...
    load_data_LoPty, load_data_HiPty, load_curtailment_cost_LoPty, load_curtailment_cost_HiPty, ...
    PV_size, PV_lifetime, PV_capital_cost, PV_maintenance_cost, PVProduction_pu, renewable_curtail_cost, ...
    battery_size, battery_lifetime, battery_capital_cost, battery_maintenance_cost, battery_max_SOC, battery_min_SOC, battery_max_C, battery_efficiency, battery_initial_SOC, SOC_intervals, squilibrium_cost, ...
    DCDC_size, DCDC_lifetime, DCDC_capital_cost, DCDC_maintenance_cost, DCDC_efficiency, ...
    inverter_size, inverter_lifetime, inverter_capital_cost, inverter_maintenance_cost, inverter_efficiency, ...
    generator_size, generator_lifetime, generator_capital_cost, fuel_consumption_function, fuel_cost_function, diesel_maintenance_cost, ...
    tank_size, tank_lifetime, tank_capital_cost, tank_maintenance_cost, tank_initial_level, level_procurement_signal, tank_procurement_volume, tank_procurement_pdf, ...
    showUpdates, cplex_options, timeout, timeRep, timeout_cost) %monthly_irradiance_values, latitude, longitude, time_zone, surfaceSlope, surfaceAzimuth)
%function_simulateYearCost(discount_rate, project_lifetime, ...
%     load, load_curtailment_cost, load_forecast, ...
%     battery_size, battery_lifetime, battery_capital_cost, battery_maintenance_cost, battery_max_SOC, battery_min_SOC, battery_max_C, battery_efficiency, battery_initial_SOC, SOC_intervals, ...
%     DCDC_size, DCDC_lifetime, DCDC_capital_cost, DCDC_maintenance_cost, DCDC_efficiency, ...
%     inverter_size, inverter_lifetime, inverter_capital_cost, inverter_maintenance_cost, inverter_efficiency, ...
%     tank_size, tank_lifetime, tank_capital_cost, tank_maintenance_cost, tank_initial_level, level_procurement_signal, tank_procurement_volume, tank_procurement_pdf, fuel_cost, ...
%     generator_size, generator_lifetime, generator_capital_cost, fuel_consumption_function, diesel_maintenance_cost, ...
%     PV_size, PV_lifetime, PV_capital_cost, PV_maintenance_cost, PVProduction_pu, PVProduction_pu_forecast)
%
%       load_forecast describes the load forecast by rows: the ith row describes the forecast of the production for the following hours
%       
%       fuel_consumption_function is a matrix of two columns: the second column specify the fuel consumption rate in pu (l/h/kW) in respect to the power specified in the first column (in pu). The lowest power in pu is assumed to be the minimum power the diesel can work
%       tank_initial_level and battery_min_soc are percentages (%)
%       tank_procurement_pdf is a vector of four elements: the first one is the standard time, the second one is the initial time the truck cannot arrive, the third one is the lambda (or a), and the fourth one is the kappa (or b)
%       battery_lifetime: thoughput lifetime (kWh)
    %tic
    
    toleranceVal = 0.00001;
    
    if exist('showUpdates', 'var') < 1
        showUpdates = 0;
    end
    if exist('cplex_options', 'var') < 1
        cplex_options = cplexoptimset('cplex');
    end
    if (exist('timeout', 'var') < 1)
        timeout = +inf;
    end
    if (exist('timeRep', 'var') < 1)
        timeRep = tic;
    end
    
    %Initialization of vectors
    nHours = size(load_data_LoPty, 1);
    
    pInverter = zeros(size(load_data_LoPty)); %Vector of the inverter's power flow (kW) (positive when supplying). Rows are time steps
    pDiesel = zeros(size(load_data_LoPty)); %Vector of power supplied by diesel (kW). Rows are time steps
    dieselCommit = zeros(size(load_data_LoPty, 1), nStepsForecast); %Matrix of the power committed (kW) by the rolling horizon approach. Rows are time steps and the column c represent the forecast for the forthcoming cth hour
    pBattery = zeros(size(load_data_LoPty)); %Power supplied by the battery (positive when discharging) (kW)
    Ebatt = zeros(size(load_data_LoPty)); %Energy stored in the battery (kWh)
    fuelConsumption = zeros(size(load_data_LoPty)); %Fuel consumption (l)
    levelTank = zeros(size(load_data_LoPty)); %liters of fuel in the tank (l)
    CurtLoad_LoPty = zeros(size(load_data_LoPty)); %Low priority curtailed load (kW)
    CurtLoad_HiPty = zeros(size(load_data_LoPty)); %High priority curtailed load (kW)
    CurtRen = zeros(size(load_data_LoPty)); %Renewable curtailment (kW)
    Cost = zeros(size(load_data_LoPty)); %Operating costs at each time step ($)
    
    PVProduction = PVProduction_pu*PV_size; %Renewable available production (kW) at each time step
    
    if tank_size > 0
        inSiteFuelPrice = fuel_cost_function(1)/(tank_size * tank_procurement_volume) + fuel_cost_function(2);
    else
        inSiteFuelPrice = 10000;
    end

%     [PVProduction, moduleTemperature, ambientTemperature, yearTiltedIrradiance, yearGlobalIrradiance, yearDiffuseIrradiance, yearBeamIrradiance, ...
%         fraction_diffuse, kt_hourly, Kt_daily, Kt_monthly ] = ...
%         function_getYearPVProduction(PV_capacity, std_profiles_ambient_temperatures, derating_factor, derating_temperature_slope, T_noct, efficiency_mppt, monthly_irradiance_values, ...
%         latitude, longitude, time_zone, surfaceSlope, surfaceAzimuth);
    %toc
    
    battery_max_power = battery_max_C * battery_size;
    
    n_hours_simulation = max(size(load_data_LoPty));
    
    availableEnergyBatt = battery_initial_SOC*battery_size; % Energy in kWh available in the BSS
    availableLevelTank = tank_initial_level*tank_size;
    
    min_battery_energy = battery_size*battery_min_SOC; % Minimum energy to be stored in the battery
    max_battery_energy = battery_size*battery_max_SOC; % Maximum energy to be stored in the battery
    
    %sort the fuel consumption map
    [~, sord_ids] = sort(fuel_consumption_function(:, 1));
    fuel_consumption_function = [fuel_consumption_function(sord_ids, 1), fuel_consumption_function(sord_ids, 2)];
    
    minimumDieselPower = generator_size*fuel_consumption_function(1, 1);
    minimumDieselCost = generator_size*fuel_consumption_function(1, 1).*fuel_consumption_function(1, 2)*inSiteFuelPrice;
    maximumDieselConsumption = generator_size*fuel_consumption_function(end, 2);
    minimumDieselConsumption = generator_size*fuel_consumption_function(1, 1)*fuel_consumption_function(1, 2);
    
    refueling_requested = false; %true if the procurement is requested and not done yet
    refueling_hour_requested = [];
    refueling_hour_occurred = [];
    
    timeMILP = zeros(n_hours_simulation / nHoursUpdate, 1);
    
    for h_year = 1:n_hours_simulation
        
        if toc(timeRep) > timeout
            Cost(h_year, 1) = +Inf;
            break;
        end
        
        
        %% Computing fuel procurement request
        if (availableLevelTank < level_procurement_signal * tank_size) && not(refueling_requested)
            refueling_requested = true;
            
            refueling_hour_requested = [refueling_hour_requested; h_year];
            refueling_hour_occurred = [refueling_hour_occurred; h_year + tank_procurement_pdf(2) + round(tank_procurement_pdf(1)*wblrnd(tank_procurement_pdf(3), tank_procurement_pdf(4)))];
        end
        
        
        %% Computing fuel refueling
        if (refueling_requested) && (h_year >= refueling_hour_occurred(end))
            refueling_requested = false;
            
            availableLevelTank = min(tank_size, availableLevelTank + tank_size * tank_procurement_volume);
            Cost(h_year, 1) = fuel_cost_function(1) + tank_size * tank_procurement_volume * fuel_cost_function(2);
        end
        
        %% Computing max battery power
        maxBatteryCharge = min(DCDC_size, min(battery_max_power, (max_battery_energy - availableEnergyBatt)/battery_efficiency/DCDC_efficiency));           %Maximum power the battery can absorbe
        maxBatteryDischarge = min(DCDC_size, min(battery_max_power, (availableEnergyBatt - min_battery_energy)*battery_efficiency*DCDC_efficiency));        %Maximum power the battery can supply
       
        %% Computing max inverter power
        maxInverterSupplying = min(inverter_size, max((maxBatteryDischarge + PVProduction(h_year, 1))*inverter_efficiency, 0));     %Maximum power the inverter can supply
        maxInverterLoading = min(inverter_size, max((maxBatteryCharge - PVProduction(h_year, 1))/inverter_efficiency, 0));          %Maximum power the inverter can absorbe
        
        %% Compunting max Diesel power due to the tank limit and inverter limit
        %computing the maximum power the diesel supply by the fuel availability
        if availableLevelTank >= maximumDieselConsumption
            maxDieselPower_tank = generator_size;
        elseif availableLevelTank <= minimumDieselConsumption
            maxDieselPower_tank = 0;
        else
            maxDieselPower_tank = internal_interp(generator_size*fuel_consumption_function(:, 1).*fuel_consumption_function(:, 2), generator_size*fuel_consumption_function(:, 1), availableLevelTank);
        end
        
        maxDieselPower_tank_inv = min(maxDieselPower_tank, maxInverterLoading + load_data_LoPty(h_year, 1) + load_data_HiPty(h_year, 1));
        if maxDieselPower_tank_inv < minimumDieselPower
            maxDieselPower_tank_inv = 0;
        end
        
        %% Computing the diesel commitment
        %The diesel commitment is updated every #nHoursUpdate hours
        if do_predictive && (mod(h_year - 1, nHoursUpdate) == 0) && (maxDieselPower_tank_inv > 0)
            %diesel commitment is update
%             if h_year > 1 %Try to speed the computations
%                 x1 = reshape(x(1:(nD+6)*nStepsForecast, :), nStepsForecast, []);
%                 x2 = 0;
%                 x3 = reshape(x(((nD+6)*nStepsForecast+2):end, :), nStepsForecast, []);
%                 x0 = [reshape([x1((nHoursUpdate+1):end,:); zeros(nHoursUpdate, size(x1, 2))], [], 1); x2; reshape([x3((nHoursUpdate+1):end,:); zeros(nHoursUpdate, size(x3, 2))], [], 1)];
%             else
%                 x0 = [];
%             end
            x0=[];
            ticMILP = tic;
            
            [x, fobiettivo,exitflag,output, dieselCommit(h_year, :), slope_diesel, offset_diesel] = function_rollingoptimizer_minVariables_HLPriority(nStepsForecast, step_size, ...
                PVProduction_pu_forecast(h_year, :)*PV_size, renewable_curtail_cost, ...
                load_forecast_LoPty(h_year, :), load_forecast_HiPty(h_year, :), load_curtailment_cost_LoPty, load_curtailment_cost_HiPty, ...
                fuel_consumption_function, inSiteFuelPrice, generator_size, diesel_maintenance_cost, ...
                inverter_size, inverter_size, inverter_efficiency, ...
                min(battery_size*battery_max_C, DCDC_size), min(battery_size*battery_max_C, DCDC_size), max_battery_energy, min_battery_energy, battery_efficiency*DCDC_efficiency, availableEnergyBatt, availableEnergyBatt, squilibrium_cost, ...
                tank_size, availableLevelTank, x0, cplex_options);
            timeMILP(floor(h_year/nHoursUpdate) +1 , 1) = toc(ticMILP);
            
            
            dieselCommit(h_year, :) = dieselCommit(h_year, :).*(dieselCommit(h_year, :)> 0);
            
            if exitflag > 0
                pDiesel(h_year, 1) = min(maxDieselPower_tank_inv, dieselCommit(h_year, 1));
            else
                error('Optimal milp dispatching not found');
            end
        else
            %diesel commitment is not updated
            dieselCommit(h_year, 1) = dieselCommit(floor((h_year-1)/nHoursUpdate)*nHoursUpdate + 1, h_year - floor((h_year-1)/nHoursUpdate)*nHoursUpdate);
            pDiesel(h_year, 1) = min(maxDieselPower_tank_inv, dieselCommit(h_year, 1));
        end
        
        %Round values
        if pDiesel(h_year, 1) < minimumDieselPower
            pDiesel(h_year, 1) = 0;
        elseif pDiesel(h_year, 1) > generator_size
            pDiesel(h_year, 1) = generator_size;
        end
        
        %% Check if current dispatching is able to supply the load (max inverter supplying)
        if pDiesel(h_year, 1) + maxInverterSupplying < load_data_LoPty(h_year, 1) + load_data_HiPty(h_year, 1)
            % load curtailment may occur, thus check the accountability to change the diesel dispatching
           
            %Calculate the cost of load curtailment with the actual diesel dispatching
            %When the available dispatched power can meet the high priority load, only low priority load is affected (case 1), otherwise all the low priority one is affected and also the high priority (case 2)
            if pDiesel(h_year, 1) + maxInverterSupplying >= load_data_HiPty(h_year,1)
                possible_load_curt_cost = (load_data_LoPty(h_year,1) + load_data_HiPty(h_year,1) - pDiesel(h_year, 1) - maxInverterSupplying)*load_curtailment_cost_LoPty;
            else
              	%No low priority load is supplied
                possible_load_curt_cost = load_data_LoPty(h_year,1)*load_curtailment_cost_LoPty + (load_data_HiPty(h_year,1) - pDiesel(h_year, 1) - maxInverterSupplying)*load_curtailment_cost_HiPty;
            end
            
            if (pDiesel(h_year, 1) > 0) || (possible_load_curt_cost > minimumDieselCost)
               % the diesel is modified if diesel is already committed or the load curtailment is more expensive than leaving the diesel at the minimum level
               
                pDiesel(h_year, 1) = min(maxDieselPower_tank_inv, max(minimumDieselPower, load_data_LoPty(h_year,1) + load_data_HiPty(h_year,1) - maxInverterSupplying));
            end
            
        end
        
        
        %% Calculate Inverter power after the check whether available dispatched power meets the load
        pInverter(h_year, 1) = load_data_LoPty(h_year, 1) + load_data_HiPty(h_year, 1) - pDiesel(h_year, 1); % balance at AC bus, assuming no load curtailment occurs
        
        %check power limits of inverter power
        if pInverter(h_year, 1) > maxInverterSupplying
            pInverter(h_year, 1) = maxInverterSupplying;
        elseif pInverter(h_year, 1) < -maxInverterLoading
            pInverter(h_year, 1) = -maxInverterLoading;
        end
        
        %% Check if production curtailment is required
        % production curtailment occurs if the load exceeds the available power supplying or the inverter capability
        
        %Evaluation of the excess renewable energy as seen by the AC bus according to the direction of the power flow through the inverter
        if pInverter(h_year, 1) >= 0
            excessPV = PVProduction(h_year, 1) - maxBatteryCharge - min(maxInverterSupplying, pInverter(h_year, 1))/inverter_efficiency; % CurtLoad can be omitted here because it is the DC balance and it is already evaluated in pInverter
            excessPV_AC = excessPV*inverter_efficiency;
        else
            excessPV = PVProduction(h_year, 1) - maxBatteryCharge + min(maxInverterLoading, abs(pInverter(h_year, 1)))*inverter_efficiency; % CurtLoad can be omitted here because it is the DC balance and it is already evaluated in pInverter
            excessPV_AC = excessPV/inverter_efficiency;
        end
        
        if excessPV_AC > 0
            %excess production exists. Therefore we firstly evaluate whether the diesel dispatching can be reduced, renewable curtailment is appliead at last.
            
            if pDiesel(h_year, 1) - min(excessPV_AC, maxInverterSupplying - pInverter(h_year, 1)) >= minimumDieselPower %It checks whether reducing the diesel dispatching, that remains higher than the minimum power level.
                     %The reduction capability is limited by the power constraint of the inverter and energy constraint at DC balance; "min(excessPV_AC, maxInverterSupplying - pInverter(h_year, 1))" execute that comparison
                     %In particular, the inverter dispatching can be increased by the amount "min(excessPV_AC, maxInverterSupplying - pInverter(h_year, 1))", which accounts for energy and power balances
                pDiesel(h_year, 1) = min(maxDieselPower_tank_inv, pDiesel(h_year, 1) - min(excessPV_AC, maxInverterSupplying - pInverter(h_year, 1)));
            else
                %check what happens if the diesel is shutted down
                
                %It is calculated the possible load curtailment if the diesel is shutted down.
                %When the inverter can supply the high priority load, the possible load curtailment is only due to the low priority load (case 1), otherwise also to the high priority one (case 2)
                if maxInverterSupplying >= load_data_HiPty(h_year,1)
                    possible_load_curt_cost = (load_data_LoPty(h_year,1) + load_data_HiPty(h_year,1) - maxInverterSupplying)*load_curtailment_cost_LoPty;
                else
                    %No energy to cover low priority load; thus low priority load is totally curtailed. The remaining power capacity supplies at most the high priority load and the remaining part is curtailed
                    possible_load_curt_cost = load_data_LoPty(h_year,1)*load_curtailment_cost_LoPty + (load_data_HiPty(h_year,1) - maxInverterSupplying)*load_curtailment_cost_HiPty;
                end

                if possible_load_curt_cost < minimumDieselCost
                    %Load curtailment is cheaper
                    pDiesel(h_year, 1) = 0;
                else
                    %Load curtailment is more expensive than running the diesel at the minimum power.
                    %Therefore, the diesel still remains operating and it might be decreased by the amount min(excessPV_AC, maxInverterSupplying - pInverter(h_year, 1))
                    pDiesel(h_year, 1) = min(maxDieselPower_tank_inv, max(minimumDieselPower, pDiesel(h_year, 1) - min(excessPV_AC, maxInverterSupplying - pInverter(h_year, 1))));
                end
            end
        end
        
        
        %% Update Inverter power after the check whether the available renewable exceeds the maximum amount that can be exploited
        pInverter(h_year, 1) = load_data_LoPty(h_year, 1) + load_data_HiPty(h_year, 1) - pDiesel(h_year, 1); % balance at AC bus, assuming no load curtailment occurs
        
        %check power limits of inverter power
        if pInverter(h_year, 1) > maxInverterSupplying
            pInverter(h_year, 1) = maxInverterSupplying;
        elseif pInverter(h_year, 1) < -maxInverterLoading
            pInverter(h_year, 1) = -maxInverterLoading;
        end
        
        %% Calculate the load curtailment
      	total_load_curt = load_data_LoPty(h_year, 1) + load_data_HiPty(h_year, 1) - pInverter(h_year, 1) - pDiesel(h_year, 1);
      	CurtLoad_LoPty(h_year, 1) = min(load_data_LoPty(h_year, 1), max(total_load_curt, 0));
       	CurtLoad_HiPty(h_year, 1) = min(load_data_HiPty(h_year, 1), max(total_load_curt - CurtLoad_LoPty(h_year, 1), 0));
        
        %% Calculate the DC DC power
            
        %Calculate the battery power flow at DC level assuming the available renewable energy be fully exploited.
        %It is a preliminary action to evaluate the DC DC power and renewable curtailment
        if pInverter(h_year, 1) >= 0
            batteryPower_DC = - PVProduction(h_year, 1) + pInverter(h_year, 1)/inverter_efficiency;
        elseif pInverter(h_year, 1) <= 0
            batteryPower_DC = - PVProduction(h_year, 1) + pInverter(h_year, 1)*inverter_efficiency;
        end
        
        %Check power battery constraints
        if batteryPower_DC >= maxBatteryDischarge
            pBattery(h_year, 1) = maxBatteryDischarge;
        elseif batteryPower_DC <= -maxBatteryCharge
            pBattery(h_year, 1) = -maxBatteryCharge;
        else
            pBattery(h_year, 1) = batteryPower_DC;
        end
        
        %% Calculate the renewable curtailment

        if (batteryPower_DC < - maxBatteryCharge)
            %The battery cannot fully harness the renewable power, do renewable curtailment
            CurtRen(h_year, 1) = - batteryPower_DC - maxBatteryCharge;
        end   
        
        
        %% Calculate and update energy stored in the battery
        
        if pBattery(h_year, 1) > 0
            Ebatt(h_year, 1) = availableEnergyBatt - abs(pBattery(h_year, 1))/battery_efficiency/DCDC_efficiency; %Ebatt is decreased by pBattery(h_year, 1)/battery_efficiency/DCDC_efficiency according to the efficiency
        else
            Ebatt(h_year, 1) = availableEnergyBatt + abs(pBattery(h_year, 1))*battery_efficiency*DCDC_efficiency; %Ebatt is increased by abs(pBattery(h_year, 1)*battery_efficiency*DCDC_efficiency) according to the efficiency
        end
        
        deltaBatt = Ebatt(h_year, 1) - availableEnergyBatt; %it calulates the difference in energy between consecutive timesteps, which is used in the error check at the end of every loop
        availableEnergyBatt = Ebatt(h_year, 1); %Updating energy available
        
        
        %% Calculate and update fuel level in the tank
        
        if pDiesel(h_year, 1) > 0
            %Calculate the fuel consumption
            fuelConsumption(h_year, 1) = internal_interp(generator_size*fuel_consumption_function(:, 1), generator_size*fuel_consumption_function(:, 1).*fuel_consumption_function(:, 2), pDiesel(h_year, 1));
        end
        
        %Update the level of the fuel in the tank
        levelTank(h_year, 1) = availableLevelTank - fuelConsumption(h_year, 1);
        availableLevelTank = levelTank(h_year, 1);
        
        
        %% Computing operating costs
        
        Cost(h_year, 1) = Cost(h_year, 1) + CurtLoad_LoPty(h_year, 1) * load_curtailment_cost_LoPty + CurtLoad_HiPty(h_year, 1) * load_curtailment_cost_HiPty;
        
        %% Check errors
        
        %checking battery erros
        if Ebatt(h_year, 1) < -toleranceVal + min_battery_energy
            error('SOC battery too low');
        elseif Ebatt(h_year, 1) > toleranceVal + max_battery_energy
            error('SOC battery too high');
        end
        
        %checking tank level
        if levelTank(h_year, 1) < -toleranceVal
            error('Tank level too low');
        elseif levelTank(h_year, 1) > toleranceVal + tank_size
            error('Tank level too high');
        end
        
        %checking battery power
        if pBattery(h_year, 1) < -(toleranceVal + maxBatteryCharge)
            error('Battery power too low in discharge');
        elseif pBattery(h_year, 1) > toleranceVal + maxBatteryDischarge
            error('Battery power too high in charge');
        end
        
        %checking inverter power
        if pInverter(h_year, 1) < -(toleranceVal + maxInverterLoading)
            error('Inverter power too low in discharge');
        elseif pInverter(h_year, 1) > toleranceVal + maxInverterSupplying
            error('Inverter power too high in charge');
        end
        
        %checking diesel power
        if ((pDiesel(h_year, 1) < -toleranceVal + minimumDieselPower) && (abs(pDiesel(h_year, 1)) > toleranceVal))
            error('Diesel operating at too low capacity');
        elseif pDiesel(h_year, 1) > toleranceVal + generator_size
            error('Diesel operating at too high capacity');
        elseif pDiesel(h_year, 1) > maxDieselPower_tank_inv + toleranceVal
            error('Diesel operating point too high');
        end
            
        %checking load curtailment
        if CurtLoad_LoPty(h_year, 1) < -toleranceVal
            error('Load curtailment negative');
        elseif CurtLoad_HiPty(h_year, 1) < -toleranceVal
            error('Load curtailment negative');
        elseif CurtLoad_LoPty(h_year, 1) > toleranceVal + load_data_LoPty(h_year, 1)
            error('Load curtailment higher than the load');
        elseif CurtLoad_HiPty(h_year, 1) > toleranceVal + load_data_HiPty(h_year, 1)
            error('Load curtailment higher than the load');
%         elseif CurtLoad(h_year, 1) > toleranceVal + load(h_year, 1) - pInverter(h_year, 1) - pDiesel(h_year, 1)
%             error('AC busbar not balanced');
        elseif abs(pInverter(h_year, 1) + pDiesel(h_year, 1) - load_data_LoPty(h_year, 1) - load_data_HiPty(h_year, 1) + CurtLoad_LoPty(h_year, 1) + CurtLoad_HiPty(h_year, 1)) > toleranceVal
            error('AC busbar not balanced');
        end
            
        %checking renewable curtailment
        if CurtRen(h_year, 1) < -toleranceVal
            error('Renewable curtailment negative');
        elseif CurtRen(h_year, 1) > toleranceVal + PVProduction(h_year, 1)
            error('Load curtailment higher than the available renewable');
%         elseif CurtRen(h_year, 1) > toleranceVal + PVProduction(h_year, 1) - pInverter(h_year, 1)/inverter_efficiency + pBattery(h_year, 1)
%             error('DC busbar not balanced');
        elseif abs(PVProduction(h_year, 1) - CurtRen(h_year, 1) + pBattery(h_year, 1) - (pInverter(h_year, 1)/inverter_efficiency * (pInverter(h_year, 1) >= 0) + pInverter(h_year, 1)*inverter_efficiency * (pInverter(h_year, 1) < 0))) > toleranceVal
            error('DC busbar not balanced');
        end
        
        %Energy balance control
        total_load_supplied = load_data_LoPty(h_year, 1) + load_data_HiPty(h_year, 1) - CurtLoad_LoPty(h_year, 1) - CurtLoad_HiPty(h_year, 1);
        lossesInv = pInverter(h_year, 1).*(pInverter(h_year, 1) >= 0)*(1/inverter_efficiency-1) + abs(pInverter(h_year, 1)).*(pInverter(h_year, 1) < 0)*(1-inverter_efficiency);
        lossesBatt = pBattery(h_year, 1).*(pBattery(h_year, 1) >= 0)*(1/battery_efficiency/DCDC_efficiency-1) + abs(pBattery(h_year, 1)).*(pBattery(h_year, 1) < 0)*(1-battery_efficiency*DCDC_efficiency);
        total_load_supplied_losses = total_load_supplied + lossesInv + lossesBatt + deltaBatt;
        if abs(total_load_supplied_losses - PVProduction(h_year, 1) + CurtRen(h_year, 1) - pDiesel(h_year, 1)) > toleranceVal
            error('Error energy balance');
        end
        
        if isnan(levelTank(h_year, 1))
            error('levelTank nan');
        end
        
        if (showUpdates > 1) && (mod(h_year, n_hours_simulation/100) == 0)
            floor(h_year/n_hours_simulation*100)
        end
    end
    
    %toc
    
    
    %% Computing battery rainflow

    [battery_rainflow,rm,rmr,rmm,batteryRainFlowTurningPoints] = rainflow(Ebatt(:,1));

    battery_n_cycles = battery_rainflow(:, 1);
    battery_deepth_cycles = battery_rainflow(:, 2);

    temp = battery_rainflow(1:end, 2:3); %column 2 range, column 3 mean
    temp((temp >= battery_size) & (temp < battery_size +0.01)) = battery_size - 0.01;
    temp = 1+floor(temp/battery_size*SOC_intervals);

    cyclesMap = zeros(SOC_intervals);

    if (max(max(temp)) > SOC_intervals)
        error('temp value exceeding SOC_intervals')
    end
    
    if battery_size > toleranceVal
        for i=1:size(temp, 1)
            if (temp(i,2) <= 0) || (temp(i,1) <= 0)
                warning('Negative values in the computation of the cyclesMap: warning!\nCycle map not created!');
                break;
            end
            cyclesMap(temp(i,2), temp(i,1)) = cyclesMap(temp(i,2), temp(i,1)) + battery_n_cycles(i);
        end
    end
    
%     figure
%     bar3(cyclesMap);
    
    
    %% Computing NPC costs
    
    costs_oem = 365*24/nHours*(sum(Cost) + sum(pDiesel > 0)*diesel_maintenance_cost*generator_size + (tank_initial_level*tank_size - levelTank(end, 1)) * fuel_cost_function(2)) + ...
        PV_maintenance_cost*PV_size + inverter_maintenance_cost*inverter_size + ...
        DCDC_maintenance_cost * DCDC_size + battery_maintenance_cost * battery_size + ...
        tank_maintenance_cost*tank_size;
    
    %computing monetary flow for each year of simulation of the assets
    PV_CF = zeros(project_lifetime+1, 1);
    DCDC_CF = zeros(project_lifetime+1, 1);
    battery_CF = zeros(project_lifetime+1, 1);
    inverter_CF = zeros(project_lifetime+1, 1);
    diesel_CF = zeros(project_lifetime+1, 1);
    tank_CF = zeros(project_lifetime+1, 1);
    
    diesel_expentancy = generator_lifetime / sum(pDiesel > 0); %Life expectancy of the generator in years
	battery_expentancy = battery_lifetime / (sum(pBattery(pBattery > 0)) / battery_size); %Life expectancy of the battery in years
    
    for t = 0:1:(project_lifetime) %the last year isn't considered. Note: the index starts from 0, thus there are +1 and -1 to compensate
        if t < project_lifetime
            %Components that age at the end of the lifetime of the project are not replaced.
            PV_CF(t+1) = PV_capital_cost(1)*(PV_size/PV_capital_cost(2))^PV_capital_cost(3)*(mod(t, PV_lifetime)==0);
            DCDC_CF(t+1) = DCDC_capital_cost(1)*(DCDC_size/DCDC_capital_cost(2))^DCDC_capital_cost(3)*(mod(t, DCDC_lifetime) ==0);
            inverter_CF(t+1) = inverter_capital_cost(1)*(inverter_size/inverter_capital_cost(2))^inverter_capital_cost(3)*(mod(t, inverter_lifetime) ==0);
            tank_CF(t+1) = tank_capital_cost(1)*(tank_size/tank_capital_cost(2))^tank_capital_cost(3)*(mod(t, tank_lifetime) == 0);
        end
        
        %This components are replaced even during the last year because they can last in the middle of the year
        battery_CF(t+1) = battery_capital_cost(1)*(battery_size/battery_capital_cost(2))^battery_capital_cost(3)*((t==0) || (floor((t-1)/battery_expentancy) < floor(t/battery_expentancy))); %Note: assumes the battery lifetime is 3.5y. This means the replacement occurs at the 4th and 7th years. the variable time (in years) / battery expentancy is lower than 1 and 2 respectively in years 3 and 6, while it is greater or equal of 1 and 2 respectively for years 4 and 7. This explains the used formula
        diesel_CF(t+1) = generator_capital_cost(1)*(generator_size/generator_capital_cost(2))^generator_capital_cost(3)*( (t==0) || (floor((t-1)/diesel_expentancy) < floor(t/diesel_expentancy))); %Note: assumes the generator lifetime is 3.5y. This means the replacement occurs at the 4th and 7th years. the variable time (in years) / generator expentancy is lower than 1 and 2 respectively in years 3 and 6, while it is greater or equal of 1 and 2 respectively for years 4 and 7. This explains the used formula
    end
    
    if not(isempty(find(PV_CF, 1, 'last')))
        PV_CF(end) = PV_CF(end) - (1 - (project_lifetime - find(PV_CF, 1, 'last') + 1)/PV_lifetime) * PV_CF(find(PV_CF, 1, 'last'));
    end
    if not(isempty(find(DCDC_CF, 1, 'last')))
        DCDC_CF(end) = DCDC_CF(end) - (1 - (project_lifetime - find(DCDC_CF, 1, 'last') + 1)/DCDC_lifetime) * DCDC_CF(find(DCDC_CF, 1, 'last'));
    end
    if not(isempty(find(battery_CF, 1, 'last')))
        battery_CF(end) = battery_CF(end) - (1 - mod(project_lifetime/battery_expentancy, 1)) *battery_CF(find(battery_CF, 1, 'last'));
    end
    if not(isempty(find(inverter_CF, 1, 'last')))
        inverter_CF(end) = inverter_CF(end) - (1 - (project_lifetime - find(inverter_CF, 1, 'last') + 1)/inverter_lifetime) * inverter_CF(find(inverter_CF, 1, 'last'));
    end
    if not(isempty(find(tank_CF, 1, 'last')))
        tank_CF(end) = tank_CF(end) - (1 - (project_lifetime - find(tank_CF, 1, 'last') + 1)/tank_lifetime) *tank_CF(find(tank_CF, 1, 'last'));
    end
    if not(isempty(find(diesel_CF, 1, 'last')))
        diesel_CF(end) = diesel_CF(end) - (1 - mod(project_lifetime/diesel_expentancy, 1)) * diesel_CF(find(diesel_CF, 1, 'last'));
    end
    
    %diesel_CF(1) = generator_capital_cost(1)*(generator_size/generator_capital_cost(2))^generator_capital_cost(3);
    
    attualization_factor = 1./(1+discount_rate).^(0:1:project_lifetime)';
    if toc(timeRep) > timeout
        total_NPC = timeout_cost;
    else
        total_NPC = sum(attualization_factor.*((PV_CF + DCDC_CF + battery_CF + inverter_CF + tank_CF + diesel_CF) + [0;ones(project_lifetime, 1)]*costs_oem));
    end

    CF = [PV_CF, DCDC_CF, battery_CF, inverter_CF, tank_CF, diesel_CF];
    
    capital_recovery_factor = discount_rate*(1+discount_rate)^project_lifetime/((1+discount_rate)^project_lifetime-1);
    
    %CoE defined as the energy price that would cover the system cost over its lifetime
    CoE = capital_recovery_factor*total_NPC / (sum(load_data_LoPty + load_data_HiPty - CurtLoad_LoPty - CurtLoad_HiPty));
    
    if showUpdates
        fprintf('\n\n\nMax MILP time: %.2f\nMin MILP time: %.2f\nAvg. MILP time: %.2f\n', max(timeMILP), min(timeMILP), mean(timeMILP));
    end
end

function [Vq] = internal_interp(X, V, Xq)
    %It interpolates the function X and V through a piece-wise linearization.
    %X and V are a N double vectors. The algorithm selects the range where Xi < Xq < Xi+1, then calculates the specific cost Vq = Vi + (Vi+1 - Vi) * (Xq - Xi) / (Xi+1 - Xi).
    %When Xq<Xi, Vq = Nan; when Xq>Xend, Vq = Nan
    X = X(:);
    V = V(:);
    Xq = Xq(:);
    
    %Variables are sorted by the X to simplify the calculations
%     [X_sorted, id] = sort(X(:), 'ascend');
%     V_sorted = V(id);
    V_sorted = V(:);
    X_sorted = X(:);
    
    n_rows = size(Xq, 1);
    
    Vq = zeros(n_rows, 1);
    
    for r = 1:n_rows
        
        if Xq(r) < X_sorted(1)
            %Xq < Xi
            Vq(r) = nan;
        elseif Xq(r) > X_sorted(end)
            %Xq > Xend
            Vq(r) = nan;
        else
            %Xi-1 < Xq < Xi
            %The following loop identify the index i (last_id) corresponding to the block
            index = 1;
            for i = 2:max(size(X_sorted))
                if Xq(r) <= X_sorted(i)
                    index = i;
                    break;
                end
            end
            
            Vq(r) = V_sorted(index - 1) + (V_sorted(index) - V_sorted(index - 1)) * (Xq(r) - X_sorted(index - 1))/(X_sorted(index) - X_sorted(index - 1));
        end
    end
end

%{

loadStruct.load = zeros(365*24, 1); % in kW
loadStruct.curtailment_cost = 1;

batteryStruct.capacity = 300; % in kW
batteryStruct.capital_cost = 10;
batteryStruct.efficiency = 98%;

inverterStruct.capacity = 100; % in kW
inverterStruct.capital_cost = 0.3;
inverterStruct.efficiency = 0.97;

tankStruct.capacity = 100; % in liters
tankStruct.capital_cost = 0.05; % in $/l
tankStruct.procurement_threshold_call = 0.1; %Per unit level of the tank the procurement is required
tankStruct.procurement_value = 10; %liters of fuel of the fuel delivery

dieselGenStruct.capacity = 50; %diesel generator capacity in kW
dieselGenStruct.capital_cost = 50; %diesel generator capacity in kW
dieselGenStruct.transport_cost = 10; %cost for each fuel transport
dieselGenStruct.transport_delivery_epdf = matrix; %pdf parameters of the fuel procurement delivery
dieselGenStruct.fuel_cost = 1; %cost in $/l

photovoltaicStruct.capacity = 100; %nominal power capacity of the PV Plant (kW)
photovoltaicStruct.capital_cost = 0.5;
photovoltaicStruct.derating_factor = 1;
photovoltaicStruct.monthly_clearness_index = zeros(12,1); %typical monthly clearness indexes
photovoltaicStruct.latitude = 1.01; %latitude of the site in degrees
photovoltaicStruct.longitude = 35; %longitude of the site in degrees
photovoltaicStruct.time_zone = 3; %time zone of the site
photovoltaicStruct.surface_slope = 0; %slope of the PV modules
photovoltaicStruct.surface_azimuth = 0; %azimuth of the PV modules respect to the south

temperatureStruct.monthlyMaxValues = zeros(12,1);
temperatureStruct.monthlyMinValues = zeros(12,1);

%}

%{

To read the MILP optimization
concatPower = tril(ones(nStepsForecast));
    
Pdiraw = x(1:(nD*nStepsForecast));
Pdi = reshape(x(1:(nD*nStepsForecast)), nStepsForecast, []);
Pd = sum(Pdi, 2);
PinvP = x(nD*nStepsForecast     +(1:nStepsForecast)); PinvP = PinvP(:);
PinvN = x((nD+1)*nStepsForecast +(1:nStepsForecast)); PinvN = PinvN(:);
Pinv = PinvP - PinvN;
PbP = x((nD+2)*nStepsForecast   +(1:nStepsForecast)); PbP = PbP(:);
PbN = x((nD+3)*nStepsForecast   +(1:nStepsForecast)); PbN = PbN(:);
Pb = PbP-PbN;
Pren = x((nD+4)*nStepsForecast   +(1:nStepsForecast));
Plc = x((nD+5)*nStepsForecast   +(1:nStepsForecast));
Cs = x((nD+6)*nStepsForecast   +1);
zdiraw = x((nD+6)*nStepsForecast   +1 + (1:(nD*nStepsForecast)));
zdi = reshape(x((nD+6)*nStepsForecast   +1 + (1:(nD*nStepsForecast))), nStepsForecast, []);
zd = sum(zdi, 2);
zi = x((2*nD+6)*nStepsForecast + 1 + (1:nStepsForecast));
zb = x((2*nD+7)*nStepsForecast + 1 + (1:nStepsForecast));
zrc = x((2*nD+8)*nStepsForecast + 1 + (1:nStepsForecast));
zbm = x((2*nD+9)*nStepsForecast + 1 + (1:nStepsForecast));
zim = x((2*nD+10)*nStepsForecast + 1 + (1:nStepsForecast));

Ebatt = availableEnergyBatt - concatPower*PbP/battery_efficiency/DCDC_efficiency + concatPower*PbN*battery_efficiency*DCDC_efficiency;

mat_D_P = zeros(nStepsForecast, nD*nStepsForecast);
mat_D_Z = zeros(nStepsForecast, nD*nStepsForecast);

for i=1:nD
    mat_D_P = mat_D_P + [zeros(nStepsForecast,(i-1)*nStepsForecast), tril(ones(nStepsForecast)), zeros(nStepsForecast,(nD-i)*nStepsForecast)] * slope_diesel(i)*step_size;
    mat_D_Z = mat_D_Z + [zeros(nStepsForecast,(i-1)*nStepsForecast), tril(ones(nStepsForecast)), zeros(nStepsForecast,(nD-i)*nStepsForecast)] * offset_diesel(i)*step_size;
end
Tdiesel = availableLevelTank - mat_D_P*Pdiraw - mat_D_Z * zdiraw;

figure
subplot(2,1,1);
plot(load_forecast(h_year, :), 'k');
hold on;
plot(load_data(h_year + (0:23)), '--m');
plot(Pinv + Pd, 'b');
plot(Pinv, '--g');
plot(Pd, 'c');
plot(Plc, 'r');

yyaxis right
hold on;
plot(Tdiesel);
hold off;
legend('Load forecast', 'Real load', 'Production (inverter+diesel)', 'Inverter', 'Diesel', 'Load curtailment', 'Tank');

subplot(2,1,2)
plot(PVProduction_pu(h_year + (0:23))*PV_size, 'g');
hold on;
plot(PVProduction_pu_forecast(h_year, :)*PV_size, '--m');
plot(Pren, 'k');
plot(Pren + Pb - PinvP/inverter_efficiency + PinvN*inverter_efficiency, 'r');
plot(Pb, 'b');
plot(- PinvP/inverter_efficiency + PinvN*inverter_efficiency, 'c');
yyaxis right
plot(Ebatt);
hold off;
legend('PV availability', 'PV forecast', 'PV production', 'DC balance', 'Battery power', 'Inverter', 'Battery energy');

figure
subplot(2,1,1)
plot(Pren + Pb, 'k')
hold on
plot(Pinv, '--y')
plot(PVProduction_pu_forecast(h_year, :)*PV_size, 'g')
plot(PVProduction_pu(h_year + (0:23))*PV_size, '--m');
plot(Pren, 'b')
plot(Pb, 'c');
yyaxis right
plot(Ebatt);
hold off;
legend('Pinv + Pb', 'Inverter', 'PV forecast', 'PV availability', 'PV production', 'Battery power', 'Battery energy');

subplot(2,1,2)
bar([reshape(zdiraw, nStepsForecast, [])*(1:nD)'/nD, zi, zb, zbm, zim, zrc]);
legend('Diesel status', 'Inverter status (positive: supplying)', 'Battery status (positive: supplying)', 'Battery saturate?', 'Inverter saturate?', 'Renewable curtailment')


%}

%{
concatPower = tril(ones(nStepsForecast));

Pd = x(0*nStepsForecast     +(1:nStepsForecast));
Fd = x(1*nStepsForecast     +(1:nStepsForecast));
PinvP = x(2*nStepsForecast     +(1:nStepsForecast)); PinvP = PinvP(:);
PinvN = x(3*nStepsForecast +(1:nStepsForecast)); PinvN = PinvN(:);
Pinv = PinvP - PinvN;
PbP = x(4*nStepsForecast   +(1:nStepsForecast)); PbP = PbP(:);
PbN = x(5*nStepsForecast   +(1:nStepsForecast)); PbN = PbN(:);
Pb = PbP-PbN;
Pren = x(6*nStepsForecast   +(1:nStepsForecast));
Plc = x(7*nStepsForecast   +(1:nStepsForecast));
Cs = x(8*nStepsForecast   +1);
zd = x(8*nStepsForecast   +1 + (1:nStepsForecast));
zi = x(9*nStepsForecast + 1 + (1:nStepsForecast));
zb = x(10*nStepsForecast + 1 + (1:nStepsForecast));
zrc = x(11*nStepsForecast + 1 + (1:nStepsForecast));
zbm = x(12*nStepsForecast + 1 + (1:nStepsForecast));
zim = x(13*nStepsForecast + 1 + (1:nStepsForecast));

Ebatt = availableEnergyBatt - concatPower*PbP/battery_efficiency/DCDC_efficiency + concatPower*PbN*battery_efficiency*DCDC_efficiency;

Tdiesel = availableLevelTank - concatPower*Fd;

figure
subplot(2,1,1);
plot(load_forecast(h_year, :), 'k');
hold on;
plot(load_data(h_year + (0:23)), '--m');
plot(Pinv + Pd, 'b');
plot(Pinv, '--g');
plot(Pd, 'c');
plot(Plc, 'r');

yyaxis right
hold on;
plot(Tdiesel);
hold off;
legend('Load forecast', 'Real load', 'Production', 'Inverter', 'Diesel', 'Load curtailment', 'Tank');

subplot(2,1,2)
plot(PVProduction_pu(h_year + (0:23))*PV_size, 'g');
hold on;
plot(PVProduction_pu_forecast(h_year, :)*PV_size, '--m');
plot(Pren, 'k');
plot(Pren + Pb - PinvP/inverter_efficiency + PinvN*inverter_efficiency, 'r');
plot(Pb, 'b');
plot(- PinvP/inverter_efficiency + PinvN*inverter_efficiency, 'c');
yyaxis right
plot(Ebatt);
hold off;
legend('PV availability', 'PV forecast', 'PV production', 'DC balance', 'Battery power', 'Inverter', 'Battery energy');

figure
subplot(2,1,1)
plot(Pren + Pb, 'k')
hold on
plot(Pinv, '--y')
plot(PVProduction_pu_forecast(h_year, :)*PV_size, 'g')
plot(Pren, 'b')
plot(Pb, 'm');
yyaxis right
plot(Ebatt);
hold off;
legend('Pinv + Pb', 'Inverter', 'PV availability', 'PV production', 'Battery power', 'Battery energy');

subplot(2,1,2)
bar([zd, zi, zb, zbm, zim, zrc]);
legend('Diesel status', 'Inverter status (positive: supplying)', 'Battery status (positive: supplying)', 'Battery saturate?', 'Inverter saturate?', 'Renewable curtailment')


%}
    
