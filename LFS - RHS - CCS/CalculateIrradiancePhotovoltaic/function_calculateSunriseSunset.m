function [ sunrise_angle, sunset_angle ] = function_calculateSunriseSunset( declinationAngle, latAngle, surfaceAzimuthAngle, slopeAngle )
%UNTITLED Summary of this function goes here
%   Detailed explanation goes here

%     syms angleW;
%     eqn = 0 == sin(declinationAngle)*sin(latAngle)*cos(slopeAngle) - sin(declinationAngle)*cos(latAngle)*sin(slopeAngle)*cos(surfaceAzimuthAngle) ...
%         +cos(declinationAngle)*cos(latAngle)*cos(slopeAngle)*cos(angleW) + cos(declinationAngle)*sin(latAngle)*sin(slopeAngle)*cos(surfaceAzimuthAngle)*cos(angleW) ...
%         + cos (declinationAngle)*sin(slopeAngle)*sin(surfaceAzimuthAngle)*sin(angleW);
%     results = solve(eqn);
%     
%     results = real(double(results));
%     
%     if (results(1) > pi)
%         results(1) = results(1) -2*pi;
%     end
%     if (results(2) > pi)
%         results(2) = results(2) -2*pi;
%     end
%     
%     sunrise_angle = min(results);
%     sunset_angle = max(results);
    
    %equation in the form of a cos(angleW) + b sin(angleW) = c
    %procedura da: http://math.stackexchange.com/questions/213545/solving-trigonometric-equations-of-the-form-a-sin-x-b-cos-x-c
    
    a = cos(declinationAngle)*sin(slopeAngle)*sin(surfaceAzimuthAngle);
    b = cos(declinationAngle)*cos(latAngle)*cos(slopeAngle) + cos(declinationAngle)*sin(latAngle)*sin(slopeAngle)*cos(surfaceAzimuthAngle);
    
    c = - sin(declinationAngle)*sin(latAngle)*cos(slopeAngle) + sin(declinationAngle)*cos(latAngle)*sin(slopeAngle)*cos(surfaceAzimuthAngle);
    
    %sqrt(a^2 + b^2) ( a/sqrt(sqrt(a^2 + b^2) * sin(angleW) + b/sqrt(a^2 + b^2)*cos(angleW)) = c
    %a/sqrt(sqrt(a^2 + b^2) = cos(beta)
    
    beta = acos(a/sqrt(a^2+b^2));
    
    xB1 = asin(c/sqrt(a^2+b^2));
    xB2 = pi-xB1;
    
    sunrise_angle = xB1 - beta;
    sunset_angle = xB2 - beta;

%     beta2 = 2*pi - beta;
%     
%     x2_= beta2 - asin(c/sqrt(a^2+b^2)) - pi;
%     
%     if abs(sunset_angle - x2) > 0.0001 || abs(sunrise_angle - x1) > 0.0001
%         error('sfkraejbgsf')
%     end
end

