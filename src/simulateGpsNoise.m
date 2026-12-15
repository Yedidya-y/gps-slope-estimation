function noise_m = simulateGpsNoise(numSamples, numTrials, sampleTime_s, noise, stream)
%SIMULATEGPSNOISE Altitude error: white noise plus slow drift, one column per trial.
%   The drift is a first-order Gauss-Markov process:
%       d[k] = a*d[k-1] + w[k],  a = exp(-T/tau),  var(w) = (1 - a^2)*driftStd^2
%   d[1] is drawn from the steady-state distribution, so the variance is constant.

a = exp(-sampleTime_s / noise.driftTimeConstant_s);
w = randn(stream, numSamples, numTrials) * noise.driftStd_m;
w(2:end, :) = w(2:end, :) * sqrt(1 - a^2);
drift_m = filter(1, [1, -a], w);

white_m = randn(stream, numSamples, numTrials) * noise.whiteStd_m;
noise_m = drift_m + white_m;
end
