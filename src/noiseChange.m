function change_m2 = noiseChange(noise, lags_s, sampleTime_s)
%NOISECHANGE Mean squared change of the altitude error over a lag [m^2].
%   Exact for the process in simulateGpsNoise:  D(L) = 2*std^2*(1 - rho(L))

a = exp(-sampleTime_s / noise.correlationTime_s);
b = exp(-sampleTime_s / noise.smoothingTime_s);
k = lags_s / sampleTime_s;
rho = (a.^(k + 1) / (1 - a^2) - b.^(k + 1) / (1 - b^2)) / (a / (1 - a^2) - b / (1 - b^2));
change_m2 = 2 * noise.std_m^2 * (1 - rho);
end