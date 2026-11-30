function [k_value, l_value, mean_W, variance_W] = function_fitWeibullCost(p_T_max, T_p_max, p_T_min, T_p_min)

syms k l;

% p_T_max = 0.9; %Probability the transport arrive in time T
% T_p_max = 1; % hours the transport arrive at probability p
% 
% p_T_min = 0.5; %Probability the transport arrive in time T
% T_p_min = 1/2; % hours the transport arrive at probability p

%E_W = 0.6522;  %Expected value of the weibull

% eqnK = 1-p_T-exp(-(T_p/(E_W/gamma(1+1/k)))^k);
% eqn1 = 1-p_T - exp(-(T_p/l)^k); %eqn1 impose the extreme value of the Weibull
% eqn2 = l*gamma(1+1/k); %eqn2 impose the average value of the Weibull
eqn1 = p_T_max == 1 - exp(- (T_p_max/l)^k);
%eqn2 = E_W == l*gamma(1+1/k);
eqn2 = p_T_min == 1 - exp(- (T_p_min/l)^k);

% k_value = double(vpasolve(eqnK, k, [0.001, +inf]))
%results = vpasolve(eqn1, eqn2, k, l, [, +inf], [-inf, + inf]);

assume(k, 'positive');
assume(l, 'positive');
results = vpasolve(eqn1, eqn2)

% l_value = E_W/gamma(1+1/k_value);
k_value = double(results.k);
l_value = double(results.l);

x=0:0.01:(3*T_p_max);
plot(x, wblpdf(x, l_value, k_value))

[mean_W, variance_W] = wblstat(l_value, k_value)

%clear k l eqn1 eqn2 results x
end