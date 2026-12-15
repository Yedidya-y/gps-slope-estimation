function [noise, lags_s, measured_m2, fitted_m2] = estimateNoise(altitude_m, sampleTime_s, maxLag_s)
%ESTIMATENOISE Fit white noise plus Gauss-Markov drift to a stationary recording.
%   Uses the mean squared altitude change over a lag L, which does not need the
%   true altitude:
%       D(L) = 2*whiteStd^2 + 2*driftStd^2*(1 - exp(-L/timeConstant)),  L > 0

maxLag = round(maxLag_s / sampleTime_s);
assert(numel(altitude_m) > 3 * maxLag, "Recording too short for the requested lags");
lags = unique(round(logspace(0, log10(maxLag), 40)))';
lags_s = lags * sampleTime_s;
measured_m2 = arrayfun(@(k) mean((altitude_m(1+k:end) - altitude_m(1:end-k)).^2), lags);
assert(all(measured_m2 > 0), "Altitude does not change: the source is probably filtered or fixed");

model = @(p) 2 * exp(2 * p(1)) + 2 * exp(2 * p(2)) * (1 - exp(-lags_s / exp(p(3))));
cost = @(p) sum(log(model(p) ./ measured_m2).^2);
options = optimset('MaxFunEvals', 5000, 'MaxIter', 5000);

% Several starting points, because the cost can have local minima.
best = Inf;
for startTime_s = [5, 30, 150]
    start = log([sqrt(measured_m2(1) / 4), sqrt(measured_m2(end) / 2), startTime_s]);
    [p, value, exitFlag] = fminsearch(cost, start, options);
    if exitFlag == 1 && value < best
        best = value;
        solution = p;
    end
end
assert(isfinite(best), "Noise fit did not converge");

fitted_m2 = model(solution);
noise.whiteStd_m          = exp(solution(1));
noise.driftStd_m          = exp(solution(2));
noise.driftTimeConstant_s = exp(solution(3));
end
