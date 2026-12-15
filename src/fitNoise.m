function noise = fitNoise(stats, lags_s, sampleTime_s)
%FITNOISE Fit the noise model to the output of revisitStatistics.
%   Least squares on the logarithm of D(L), with 2*noiseStd^2 as the value at a
%   very long lag.

valid = ~isnan(stats.change_m2);
assert(nnz(valid) >= 5, "Too few lags with enough data to fit the noise model");
measured_m2 = [stats.change_m2(valid), 2 * stats.noiseStd_m^2];
toNoise = @(p) struct('std_m', exp(p(1)), 'correlationTime_s', exp(p(2)) + exp(p(3)), 'smoothingTime_s', exp(p(3)));
model = @(p) [noiseChange(toNoise(p), lags_s(valid), sampleTime_s), 2 * exp(2 * p(1))];
cost = @(p) sum(log(model(p) ./ measured_m2).^2);
options = optimset('Display', 'off', 'MaxFunEvals', 20000, 'MaxIter', 20000);

% Several starting points, because the cost can have local minima.
best = Inf;
for correlationTime_s = [20, 60, 200]
    for smoothingTime_s = [0.5, 2, 5]
        start = log([stats.noiseStd_m, correlationTime_s, smoothingTime_s]);
        [p, value, exitFlag] = fminsearch(cost, start, options);
        if exitFlag == 1 && value < best
            best = value;
            solution = p;
        end
    end
end
assert(isfinite(best), "Noise fit did not converge");
noise = toNoise(solution);
end