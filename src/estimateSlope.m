function slope = estimateSlope(method, tuning, altitude_m, distance_m, sampleTime_s, estimator)
%ESTIMATESLOPE Causal slope estimate from altitude, one column per trial.
%   method   tuning
%   "raw"          unused ([])
%   "average"      window length [samples]
%   "butterworth"  cutoff frequency [Hz]
%   "kalman"       slope random-walk intensity [1/sqrt(s)]
%   distance_m is the distance travelled (wheel sensor), one column.
%   Every method uses only present and past samples, as the ESP32 must.

if method == "kalman"
    slope = kalmanSlope(altitude_m, tuning, distance_m, sampleTime_s, estimator.kalman);
    return
end

% Altitude and distance pass through the same filter, so they are delayed
% equally and their ratio stays correct while the speed changes.
climb_m   = diff(smooth(method, tuning, altitude_m, sampleTime_s), 1, 1);
advance_m = diff(smooth(method, tuning, distance_m, sampleTime_s), 1, 1);
advance_m = max(advance_m, estimator.minSpeed_mps * sampleTime_s);   % no division by ~0 when stopped
slope = [zeros(1, size(altitude_m, 2)); climb_m ./ advance_m];
end

function y = smooth(method, tuning, x, sampleTime_s)
switch method
    case "raw"
        y = x;
    case "average"
        y = movmean(x, [tuning - 1, 0], 1);
    case "butterworth"
        [b, a] = butterworthLowpass(tuning, 1 / sampleTime_s);
        y = filter(b, a, x - x(1, :)) + x(1, :);          % avoids a start-up step
    otherwise
        error("Unknown method: %s", method);
end
end
