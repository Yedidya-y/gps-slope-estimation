function noise_m = simulateGpsNoise(numSamples, numTrials, sampleTime_s, noise, stream)
%SIMULATEGPSNOISE Altitude error, one column per trial.
%   Slowly varying random error (first-order Gauss-Markov with correlationTime_s),
%   smoothed by a second first-order filter (smoothingTime_s), because the GPS
%   receiver already smooths its altitude output. Scaled to the variance std_m^2.

a = exp(-sampleTime_s / noise.correlationTime_s);
b = exp(-sampleTime_s / noise.smoothingTime_s);      % 0 when there is no smoothing
assert(a > b, "The correlation time must be longer than the smoothing time");

% Start-up samples are dropped, so the variance is constant from the first sample.
startUp = ceil(10 * noise.correlationTime_s / sampleTime_s);
w = randn(stream, startUp + numSamples, numTrials);
n = filter(1, [1, -b], filter(1, [1, -a], w));
variance = (a / (1 - a^2) - b / (1 - b^2)) / ((a - b) * (1 - a * b));
noise_m = n(startUp + 1:end, :) * noise.std_m / sqrt(variance);
end