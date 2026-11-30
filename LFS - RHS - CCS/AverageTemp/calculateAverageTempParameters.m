load('TempData.mat');

matrixA = [];

matrixA = [3/4 1/8 zeros(1,9) 1/8];

for m = 1:10
    matrixA = [matrixA; zeros(1,m-1), 1/8, 3/4, 1/8, zeros(1,10-m)];
end
matrixA = [matrixA; 1/8 zeros(1,9) 1/8 3/4];

maxTemp = linsolve(matrixA, extremeValuesMonthly(:,1));
minTemp = linsolve(matrixA, extremeValuesMonthly(:,2));

standardTemperatureMonthly = zeros(12, 24);
yearTemperature = zeros(365*24, 1);

stdProfile = (TemperatureJanuary - min(TemperatureJanuary))/(max(TemperatureJanuary)-min(TemperatureJanuary));

for m = 1:12
    
    nDays = 30;
    if m == 12
        nDays = 35;
    end
    
    previousM = m-1;
    if previousM < 1
        previousM = 12;
    end
    nextM = m+1;
    if nextM > 12
        nextM = 1;
    end
    
%     minMTemp = (1/8*minTemp(previousM) + 3/4*minTemp(m) + 1/8*minTemp(nextM));
%     maxMTemp = (1/8*maxTemp(previousM) + 3/4*maxTemp(m) + 1/8*maxTemp(nextM));
    
    standardTemperatureMonthly(m, :) = minTemp(m) + (maxTemp(m) - minTemp(m))*stdProfile;%minMTemp + (maxMTemp - minMTemp) * stdProfile;
    
    for d = 1:nDays
            
        %interpolate linearly the temperature profile between months
        if d <= nDays/2
            minTempD = (1-(nDays/2+d)/nDays)*minTemp(previousM) + (nDays/2+d)/nDays*minTemp(m);
            maxTempD = (1-(nDays/2+d)/nDays)*maxTemp(previousM) + (nDays/2+d)/nDays*maxTemp(m);
        else
            minTempD = (1-(d-nDays/2)/nDays)*minTemp(m) + (d-nDays/2)/nDays*minTemp(nextM);
            maxTempD = (1-(d-nDays/2)/nDays)*maxTemp(m) + (d-nDays/2)/nDays*maxTemp(nextM);
        end
        
        yearTemperature((m-1)*30*24 + (d-1)*24 + (1:24),1) = minTempD + (maxTempD - minTempD) * stdProfile;
    end
    
end

save('TempData.mat', 'maxMTemp', 'minMTemp', 'extremeValuesMonthly', 'TemperatureJanuary', 'standardTemperatureMonthly', 'yearTemperature');