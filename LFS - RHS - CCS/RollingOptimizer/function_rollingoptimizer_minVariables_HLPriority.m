function [x, fobiettivo,exitflag,output, Pd, slope_diesel, offset_diesel] = function_rollingoptimizer_minVariables_HLPriority(nSteps, step_size, ...
    renewable_av, renewable_curtail_cost, ...
    load_data_LoPty, load_data_HiPty, load_curtail_cost_LoPty, load_curtail_cost_HiPty, ...
    fuel_consumption_function, fuel_price, pDiesel, maintenance_diesel, ...
    PinvPMax,PinvNMax, eta_inv, ...
    PbattPMax, PbattNMax, Ebmax, Ebmin, eta_batt, Ebin, Ebobj, squilibrium_cost, ...
    Tmax, Tin, x0, cplex_options)
    %Input parameter description
    %   nSteps: the number of optimization steps related to the optimization window and the resolution step
    %   step_size: it's the time resolution in h (i.e step_size = 1 at hourly discretization, step_size = 0.25 at 15 min time resolution)
    %   renewable_av: it's a double vector of nSteps elements, each one corresponding to the available renewable production in kW at the corresponding time step.
    %   renewable_curtail_cost: it's a double vector of nSteps elements, each one corresponding to the renewable curtailment cost ($/kWh) at the corresponding time step
    %   load_data_LoPty: it's a double vector of nSteps elements, each one corresponding to the low priority load demand in kW at the corresponding time step.
    %   load_data_HiPty: it's a double vector of nSteps elements, each one corresponding to the high priority load demand in kW at the corresponding time step.
    %   load_curtail_cost_LoPty: it's the load curtailment cost corresponding to the low priotity load ($/kWh)
    %   load_curtail_cost_HiPty: it's the load curtailment cost corresponding to the high priotity load ($/kWh)
    %   fuel_consumption_function: it's a matrix of two columns and N rows that describe the specific fuel consumption map of the diesel generator in pu.
    %                               In each row specifies, the second column specifies the fuel specific consumption ...
    %                               of the diesel generator working at the power rate in pu specified in the first column.
    %                               The first value of the first column represents also the minimum working point of the diesel generator in p.u.
    %                               *The actual model assumes the consumption function to be a convex function (2nd derivative always non-negative) and the model is piece-wise linear*
    %                               Example: i.e. fuel_consumption_function =   [0.1 0.9; The minimum working point of the generator is 10% of the nominal capacity, and
    %                                                                                     at that point, the specific diesel consumption is 0.9 l/kWh
    %                                                                             1  0.3] At the 100% of the nominal capacity, the specific diesel consumption is 0.3 l/kWh
    %   fuel_price: fuel price in $/l
    %   pDiesel: nominal capacity of the diesel generator in kW
    %   maintenance_diesel: maintenance cost of the diesel generator when running in $/h
    %   PinvPMax: maximum power the inverter can supply to AC in kW
    %   PinvNMax: maximum power the inverter can absorb from AC in kW
    %   eta_inv: inverter efficiency in pu i.e. 0.96 corresponds to 96% of efficiency
    %   PbattPMax: maximum power the battery can supply to DC in kW
    %   PbattNMax: maximum power the battery can absorb from DC in kW
    %   Ebmax: maximum energy stored in the battery in kWh
    %   Ebmin: minimum energy stored in the battery in kWh
    %   Ebin: initial energy stored in the battery at time step 0th in kWh
    %   Ebobj: objective value of the energy stored in the battery at the final time step (the nSteps-th) in kWh. When the final battery state of charge is lower than this objective,
    %                               a overuse battery cost occurs, which is linear to the missing energy (Ebobj - Ebfinal)
    %   eta_batt: battery efficiency in pu i.e. 0.99 corresponds to 99% of efficiency
    %   squilibrium_cost: specific cost in $/kWh of the missing energy when the battery is overused and the final value is lower than the objective one
    %   Tmax: (not used) maximum capacity of the fuel tank (l)
    %   Tin: initial fuel available in the tank (l)
    %   x0: (optional) it is an initial guess for the optimal solution x. This is a cplex parameter possibly to fasten the computation speed
    %   cplex_options: (optional) additional cplex options
    %
    %Output parameters
    %   x: optimal vector solution. The code to extract all the variables is copied and commented below.
    %       Pd = x(0*nSteps     +(1:nSteps)); %Optimal diesel dispatching at each time step (kW) (Double vector of nSteps elements, one per each time step)
    %       Fd = x(1*nSteps     +(1:nSteps)); %Fuel consumption (l) at each time step (kW) (Double vector of nSteps elements, one per each time step)
    %       PinvP = x(2*nSteps     +(1:nSteps)); %Inverter production when supplying power to AC at each time step (kW) (Double vector of nSteps elements, one per each time step). When the inverter absorbs power, PinvP equals 0
    %       PinvN = x(3*nSteps +(1:nSteps)); %Inverter production when absorbing from AC at each time step (kW) (Double vector of nSteps elements, one per each time step). When the inverter supplies power, PinvN equals 0
    %       Pinv = PinvP - PinvN; %Inverter production (kW) (Double vector of nSteps elements, one per each time step) Positive when it supplies, negative otherwise
    %       PbP = x(4*nSteps   +(1:nSteps)); %Battery power flow when discharging (it supplies power to DC) at each time step (kW) (Double vector of nSteps elements, one per each time step). When the battery absorbs power, PbP equals 0
    %       PbN = x(5*nSteps   +(1:nSteps)); %Battery power flow when charging (it absorbs power from DC) at each time step (kW) (Double vector of nSteps elements, one per each time step). When the battery supplies power, PbN equals 0
    %       Pb = PbP-PbN; %Battery power flow (kW) (Double vector of nSteps elements, one per each time step) Positive during discharge, negative otherwise
    %       Prc = x(6*nSteps   +(1:nSteps)); %Renewable power curtailment at each time step (kW) (Double vector of nSteps elements, one per each time step)
    %       PlcLo = x(7*nSteps   +(1:nSteps)); %Low priority load curtailment at each time step (kW) (Double vector of nSteps elements, one per each time step)
    %       PlcHi = x(8*nSteps   +(1:nSteps)); %High priority load curtailment at each time step (kW) (Double vector of nSteps elements, one per each time step)
    %       DEb = x(9*nSteps   +1); %Overuse battery (kWh) (scalar value). When the final energy stored in the battery (Ebfinal) is lower than the objective value, DEb = Ebobj - Ebfinal, otherwise it is 0
    %       zd = x(9*nSteps   +1 + (1:nSteps)); %Diesel status at each time step (0: not operating, 1: operating). (Double vector of nSteps elements, one per each time step)
    %       zi = x(10*nSteps + 1 + (1:nSteps)); %Inverter status at each time step (0: supplying to AC, 1: absorbing from AC). (Double vector of nSteps elements, one per each time step)
    %       zb = x(11*nSteps + 1 + (1:nSteps)); %Battery status at each time step (0: discharging, 1: charging). (Double vector of nSteps elements, one per each time step)
    %       concatPower = tril(ones(nSteps))'; %Matrix to calculate the storage variables
    %       Ebatt = Ebin - PbP*concatPower/eta_batt + PbN*concatPower*eta_batt; %Energy stored in the battery at each time step (kWh) (Double vector of nSteps elements, one per each time step)
    %       Tdiesel = Tin - Fd*concatPower; %Fuel availability in the tank at each time step (l) (Double vector of nSteps elements, one per each time step)
    %   fobiettivo: minimized objective function value ($)
    %   exitflag: exit flag of the cplex solution
    %   output: output structure of the cplex solution
    %   Pd: optimal diesel dispatching (kW)
    %   slope_diesel: slope of each piece-wise linearization of the fuel consumption function (l/kWh)
    %   offset_diesel: intercept of each piece-wise linearization of the fuel consumption function (l)
    
    if (exist('x0', 'var') < 1)
        x0 = [];
    end

    if (exist('cplex_options', 'var') < 1)
        cplex_options = cplexoptimset('cplex');
    end
    
%     load_data_LoPty = load_data_LoPty(:);
%     load_data_HiPty = load_data_HiPty(:);
%     
%     renewable_curtail_cost = renewable_curtail_cost(:);
%     load_curtail_cost_LoPty = load_curtail_cost_LoPty(:);
%     load_curtail_cost_HiPty = load_curtail_cost_HiPty(:);
    
    %% Init parameters
    diesel_cost = fuel_consumption_function(:,2).*fuel_consumption_function(:,1)*pDiesel;
    
    slope_diesel = ([diesel_cost; 0] - [0; diesel_cost])./([fuel_consumption_function(:,1); 0]*pDiesel - [0; fuel_consumption_function(:,1)]*pDiesel);
    slope_diesel = slope_diesel(2:(end-1));
    
    offset_diesel = diesel_cost(1:(end-1)) - slope_diesel.*fuel_consumption_function(1:(end-1),1)*pDiesel;

    eye_M = eye(nSteps);
    one_c = ones(nSteps,1);
    one_r = ones(1, nSteps);
    zero_M = zeros(nSteps);
    zero_c = zeros(nSteps, 1);
    zero_r = zeros(1, nSteps);
    
    nD = size(fuel_consumption_function, 1)-1;
    
    nHourlyVariables = 9; % Pd, Fd, Pinv+, Pinv-, Pb+, Pb-, PlcHi, PlcLo, Prc
    nWindowVariable = 1; %Cds
    nHourlyBinary = 3; % zd, zi, zb
    
    nContinuosVariables = nHourlyVariables*nSteps + nWindowVariable;
    nDiscreteVariables = nHourlyBinary*nSteps;
    
    nTotalVariables = nContinuosVariables + nDiscreteVariables;
    
    minDiesel = fuel_consumption_function(1,1)*pDiesel;
    maxDiesel = fuel_consumption_function(end,1)*pDiesel;
    
    M_fuel_consump = diesel_cost(end)*1.5; %The M values is used to select the fuel consumption range. It has to be big enough to do it, so it is selected to be higher than the maximum fuel consumption
    
    %% Objective function
    %                       [Pd,        Fd,                 Pinv+,      Pinv-,      Pb+,        Pb-,        Prc,                            PlcLo,                              PlcHi,                          	DEb,                zd,                         zi,         zb, 
   %                        [zero_M,    zero_M,             zero_M,     zero_M,     zero_M,     zero_M,   	zero_M,                         zero_M,                             zero_M,                             zero_c,         	zero_M,                     zero_M,     zero_M];
    
    f_obj =                 [zero_r,    one_r*fuel_price,	zero_r,     zero_r,     zero_r,     zero_r,     renewable_curtail_cost(:)',   	one_r*load_curtail_cost_LoPty,   	one_r*load_curtail_cost_HiPty,   	squilibrium_cost,  	one_r*maintenance_diesel,  	zero_r,     zero_r];

   
    %% Constraints
    %                       [Pd,                        Fd,                 Pinv+,      Pinv-,      Pb+,        Pb-,        Prc,        PlcLo,    	PlcHi,    	DEb,      	zd,                     zi,         zb         
   %                        [zero_M,                    zero_M,             zero_M,     zero_M,     zero_M,     zero_M,     zero_M, 	zero_M, 	zero_M, 	zero_c,  	zero_M,                 zero_M,     zero_M];
    
    %fuel cosumption constraints
    %The positivity constraint is automatically guaranteed
	concatPower = tril(ones(nSteps));
    
	fuel_consump1_A=        zeros(nD*nSteps, nTotalVariables);
	fuel_consump1_b=        zeros(nD*nSteps, 1);
    
    for i=1:nD
        fuel_consump1_A(nSteps * (i-1) + (1:nSteps), :) =  ...
                            [+eye_M*slope_diesel(i),	-eye_M/step_size, 	zero_M,     zero_M,     zero_M,     zero_M,     zero_M,     zero_M,     zero_M,     zero_c,     eye_M*M_fuel_consump, 	zero_M,     zero_M];
        
        fuel_consump1_b(nSteps * (i-1) + (1:nSteps), :) =  ...
                            one_c*(M_fuel_consump - offset_diesel(i));
    end

	fuel_consump2_A=        [zero_M,                    concatPower,        zero_M,     zero_M,     zero_M,     zero_M,     zero_M,     zero_M,     zero_M, 	zero_M,     zero_c,                 zero_M,     zero_M];
	fuel_consump2_b=        one_c*Tin;
    
    
    %squilibrium constraints
    %                       [Pd,                        Fd,      	Pinv+,      Pinv-,      Pb+,                        Pb-,                        Prc,        PlcLo,    	PlcHi,    	DEb,      	zd,         zi,         zb
   %                        [zero_M,                    zero_M, 	zero_M,     zero_M,     zero_M,                     zero_M,                     zero_M,  	zero_M, 	zero_M,     zero_c,  	zero_M, 	zero_M,     zero_M];
    
    %positivity constraint ignored
    
    squilibrium_costs_A =  [zero_r,                     zero_r,     zero_r,  	zero_r,     one_r/eta_batt*step_size,	-one_r*eta_batt*step_size,	zero_r,     zero_r,     zero_r,     -1,         zero_r,   	zero_r,     zero_r];    
    squilibrium_costs_b =  -(Ebobj - Ebin);
    
    %AC balance
    %                       [Pd,          	Fd,      	Pinv+,          Pinv-,          Pb+,      	Pb-,    	Prc,        PlcLo,    	PlcHi,    	DEb,      	zd,         zi,         zb
   %                        [zero_M,     	zero_M, 	zero_M,         zero_M,         zero_M, 	zero_M,  	zero_M,  	zero_M,     zero_M, 	zero_c,  	zero_M, 	zero_M,     zero_M];
    balance_AC_Aeq =        [eye_M,       	zero_M,   	eye_M,          -eye_M,         zero_M,     zero_M,     zero_M,     eye_M,      eye_M,      zero_c,     zero_M,   	zero_M,     zero_M];    
    balance_AC_beq =        load_data_HiPty(:)+load_data_LoPty(:);
    
    %DC balance
    balance_DC_Aeq =        [zero_M,        zero_M,     -eye_M/eta_inv,	eye_M*eta_inv,	eye_M,      -eye_M,     -eye_M,     zero_M,     zero_c,     zero_M,   	zero_M,     zero_M,     zero_M];
    balance_DC_beq =        -renewable_av(:);
    
    %                       [Pd,          	Fd,      	Pinv+,    	Pinv-,          Pb+,      	Pb-,    	Pren,       PlcLo,    	PlcHi,    	DEb,      	zd,         zi,                 zb
   %                        [zero_M,     	zero_M, 	zero_M,   	zero_M,         zero_M, 	zero_M,  	zero_M,  	zero_M, 	zero_M,     zero_c,  	zero_M, 	zero_M,             zero_M];
    
    %Inverter constraints
    %ignored positive constraints
    
    inverter1_A =           [zero_M,        zero_M,     eye_M,      zero_M,         zero_M,     zero_M,     zero_M,     zero_M,     zero_M,     zero_c,     zero_M,  	-PinvPMax*eye_M,	zero_M];
    inverter1_b =           zero_c;
        
    inverter2_A =           [zero_M,        zero_M,     zero_M,     eye_M,          zero_M,     zero_M,     zero_M,     zero_M,     zero_M,     zero_c,     zero_M,  	PinvNMax*eye_M,  	zero_M];
    inverter2_b =           one_c*PinvNMax;
    
    %Battery power constraints
    %ignored positively contraints
        
    battery1_A =            [zero_M,        zero_M,     zero_M,     zero_M,         eye_M,      zero_M,     zero_M,     zero_M,     zero_M,     zero_c,     zero_M,  	zero_M,             -PbattPMax*eye_M];
    battery1_b =            zero_c;
        
    battery2_A =            [zero_M,        zero_M,     zero_M,     zero_M,         zero_M,     eye_M,      zero_M,     zero_M,     zero_M,     zero_c,     zero_M,  	zero_M,             PbattNMax*eye_M];
    battery2_b =            one_c*PbattNMax;
    
    %Battery energy constraints
    %                       [Pd,          	Fd,      	Pinv+,    	Pinv-,  	Pb+,                                Pb-,                                Pren,       PlcLo,    	PlcHi,    	DEb,      	zd,         zi,                 zb
   %                        [zero_M,     	zero_M, 	zero_M,   	zero_M,  	zero_M,                             zero_M,                             zero_M,  	zero_M, 	zero_M,     zero_c,  	zero_M, 	zero_M,             zero_M];
        
    battery3_A =            [zero_M,        zero_M,     zero_M,     zero_M,     -concatPower/eta_batt*step_size,  	concatPower*eta_batt*step_size,     zero_M,     zero_M,     zero_M,     zero_c,     zero_M,  	zero_M,             zero_M];
    battery3_b =            one_c*(Ebmax - Ebin);
    
    battery4_A =            [zero_M,        zero_M,     zero_M,     zero_M,     concatPower/eta_batt*step_size,  	-concatPower*eta_batt*step_size,    zero_M,     zero_M,     zero_M,     zero_c,     zero_M,  	zero_M,             zero_M];
    battery4_b =            one_c*(Ebin - Ebmin);
    
    %Renewable constraints

    %                       [Pd,          	Fd,      	Pinv+,    	Pinv-,  	Pb+,     	Pb-,      	Pren,       PlcLo,    	PlcHi,    	DEb,      	zd,                 zi,       	zb
   %                        [zero_M,     	zero_M, 	zero_M,   	zero_M,  	zero_M,    	zero_M,   	zero_M,  	zero_M,     zero_M, 	zero_c,  	zero_M,             zero_M,   	zero_M];
    %Diesel constraints
    
    diesel1_A =              [eye_M,     	zero_M, 	zero_M,   	zero_M,  	zero_M,   	zero_M,   	zero_M,  	zero_M,     zero_M, 	zero_c,  	-eye_M*maxDiesel, 	zero_M,   	zero_M];
    diesel1_b =              zero_c;
    
    diesel2_A =              [-eye_M,     	zero_M, 	zero_M,   	zero_M,  	zero_M,   	zero_M,   	zero_M,  	zero_M,     zero_M, 	zero_c,  	eye_M*minDiesel,   	zero_M,   	zero_M];
    diesel2_b =              zero_c;
    
    %Load curtailment
    curtailment1_A =        [zero_M,     	zero_M, 	zero_M,   	zero_M,  	zero_M, 	zero_M,     zero_M,  	eye_M,      zero_M,     zero_c,  	zero_M,             zero_M,   	zero_M];
    curtailment1_b =        load_data_LoPty(:);
    curtailment2_A =        [zero_M,     	zero_M, 	zero_M,   	zero_M,  	zero_M, 	zero_M,     zero_M,  	zero_M,     eye_M,      zero_c,  	zero_M,             zero_M,   	zero_M];
    curtailment2_b =        load_data_HiPty(:);
    
   %set renewable limits and curtailment logic
    renewable_A =           [zero_M,        zero_M,     zero_M,   	zero_M,  	zero_M,     zero_M,     eye_M,      zero_M,     zero_M,     zero_c,     zero_M,             zero_M,     zero_M];
    renewable_b =           renewable_av(:);
    
    
    A = [fuel_consump1_A; fuel_consump2_A; ...
        squilibrium_costs_A; ...
        inverter1_A; inverter2_A; ...
        battery1_A; battery2_A; battery3_A; battery4_A; ...
        diesel1_A; diesel2_A; ...
        curtailment1_A; curtailment2_A; ...
        renewable_A];
    
    b = [fuel_consump1_b; fuel_consump2_b; ...
        squilibrium_costs_b; ...
        inverter1_b; inverter2_b; ...
        battery1_b; battery2_b; battery3_b; battery4_b; ...
        diesel1_b; diesel2_b; ...
        curtailment1_b; curtailment2_b;...
        renewable_b];
    
    Aeq = [balance_AC_Aeq; balance_DC_Aeq];
    
    beq = [balance_AC_beq; balance_DC_beq];
    
    ctype = [repmat('S',1,nContinuosVariables), repmat('B',1,nDiscreteVariables)];
    
    [x,fobiettivo,exitflag,output]=cplexmilp(f_obj, A, b, Aeq, beq,[],[],[], zeros(size(f_obj)), [], ctype, x0, cplex_options);
    
    if max(size(x)) < 1
        warning('no convergence of MILP: no diesel dispatching');
        Pd = zeros(1, nSteps);
    else
        Pd = x(0*nSteps     +(1:nSteps));
    end
    
end

function [exitcode] = text_validity_fuel_consumption(fuel_consumption_function, pDiesel, toleranceVal)
% This function tests whether fuel_consumption_function is a convex function.
% It shows the piece-wise linearization and the cost-function used in the model with the assumption of convex function and with rows ordered in ascending mode with the first column.
% When the two function do not match, fuel_consumption_function cannot be simulated with the previous optimization code.
% Input parameters
%   fuel_consumption_function: it is the same parameter of the previous optimization function.
%   pDiesel: (optional, default 1) size of the diesel generator
%   toleranceVal: (optional, default 1e-6) tolerance value to distinguish the matching of the curves
% Output parameters:
%   exitcode: it is the exit code of the procedure and the description of the possible values is described below.
%           1: fuel_consumption_function is convex and sorted as required
%           -1: fuel_consumption_function is not convex
%           -2: fuel_consumption_function is not sorted
%           -3: fuel_consumption_function is neither convex nor sorted

    if exist('toleranceVal', 'var') < 1
        toleranceVal = 1e-6;
    end
    if exist('pDiesel', 'var') < 1
        pDiesel = 1;
    end
    
    fuel_consumption_function_Ppu_sorted = sort(fuel_consumption_function(:,1), 'ascend');
    isSorted = ~any(abs(fuel_consumption_function_Ppu_sorted - fuel_consumption_function(:,1)) > toleranceVal); %It equals 1 when fuel_consumption_function is not sorted 
    
    diesel_cost = fuel_consumption_function(:,2).*fuel_consumption_function(:,1)*pDiesel;
    
    slope_diesel = ([diesel_cost; 0] - [0; diesel_cost])./([fuel_consumption_function(:,1); 0]*pDiesel - [0; fuel_consumption_function(:,1)]*pDiesel);
    slope_diesel = slope_diesel(2:(end-1)); %Slope of each piece of cost function linearization
    
    offset_diesel = diesel_cost(1:(end-1)) - slope_diesel.*fuel_consumption_function(1:(end-1),1)*pDiesel; %Intercept of each piece of cost linearization
    
    X = (fuel_consumption_function(1,1):0.01:fuel_consumption_function(end,1))*pDiesel; %X to draw plot
    Y_interp = interp1(fuel_consumption_function(:,1)*pDiesel,fuel_consumption_function(:,1).*fuel_consumption_function(:,2)*pDiesel, X); %Typical piece-wise linearization method. It does not required the function to be convex
    
    %The following 6 lines calculate the cost function of the diesel generator as the optimization model does. Y_interp must correspond to Y_optimizationfunction.
    Y_optimizationfunction = offset_diesel(1) + slope_diesel(1)*X;
    if size(slope_diesel, 1) > 1
        for i=2:size(slope_diesel, 1)
            Y_optimizationfunction=max(Y_optimizationfunction, offset_diesel(i) + slope_diesel(i)*X);
        end
    end
    
    isConvex = ~any(abs(Y_optimizationfunction - Y_interp) > toleranceVal); %It equals 1 when fuel_consumption_function is not sorted 
    
    if isConvex && isSorted
        exitcode = 1;
    elseif ~isConvex && isSorted
        exitcode = -1;
    elseif isConvex && ~isSorted
        exitcode = -2;
    elseif ~isConvex && ~isSorted
        exitcode = -3;
    end
    
    exitcode
    
    figure('name', 'Comparison between standard piece-wise linearization and simplified one assuming the function to be convex')
    plot(X, Y_interp, 'b');
    hold on;
    plot(X, Y_optimizationfunction, 'r');
    hold off;
    legend('Standard piece-wise linearization of fuel consumption', 'Simplified version assuming it is a convex function');
    xlabel('Diesel power (kW)');
    ylabel('Fuel consumption (l)');
    
end
    

%{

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
Plc = x(7*nSteps   +(1:nSteps));
Cs = x(8*nSteps   +1);
zd = x(8*nSteps   +1 + (1:nSteps));
zi = x(9*nSteps + 1 + (1:nSteps));
zb = x(10*nSteps + 1 + (1:nSteps));

Ebatt = Ebin - concatPower*PbP/eta_batt + concatPower*PbN*eta_batt;

mat_D_P = zeros(nSteps, nD*nSteps);
mat_D_Z = zeros(nSteps, nD*nSteps);

for i=1:nD
    mat_D_P = mat_D_P + [zeros(nSteps,(i-1)*nSteps), tril(ones(nSteps)), zeros(nSteps,(nD-i)*nSteps)] * slope_diesel(i)*step_size;
    mat_D_Z = mat_D_Z + [zeros(nSteps,(i-1)*nSteps), tril(ones(nSteps)), zeros(nSteps,(nD-i)*nSteps)] * offset_diesel(i)*step_size;
end
Tdiesel = Tin - concatPower*Pd;

figure
subplot(2,1,1);
plot(load_data, 'k');
hold on;
plot(Pinv + Pd, 'b');
plot(Pinv, 'g');
plot(Pd, 'c');
plot(Plc, 'r');

yyaxis right
hold on;
plot(Tdiesel);
hold off;
legend('Load request', 'Production', 'Inverter', 'Diesel', 'Load curtailment', 'Tank');

subplot(2,1,2)
plot(renewable_av, 'g');
hold on;
plot(renewable_av-Pr, 'k');
plot(renewable_av-Pr + Pb - PinvP/eta_inv + PinvN*eta_inv, 'r');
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
plot(renewable_av, 'g')
plot(renewable_av-Pr, 'b')
plot(Pb, 'm');
yyaxis right
plot(Ebatt);
hold off;
legend('Pinv + Pb', 'Inverter', 'PV availability', 'PV production', 'Battery power', 'Battery energy');

subplot(2,1,2)
bar([reshape(zdiraw, nSteps, [])*(1:nD)'/nD, zi, zb]);
legend('Diesel status', 'Inverter status (positive: supplying)', 'Battery status (positive: supplying)', 'Battery saturate?', 'Inverter saturate?', 'Renewable curtailment')

    
%}