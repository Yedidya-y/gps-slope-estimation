function delay_s = measureDelay(method, tuning, speed_mps, sampleTime_s, estimator)
%MEASUREDELAY Delay of an estimator for slowly changing slopes [s].
%   Feeds a noise-free slope that grows linearly, slope(t) = c*t, at constant
%   speed. Once settled, a linear filter returns c*(t - delay), so the lag is
%   read off directly. This equals the group delay at zero frequency.
%   The Kalman filter's delay depends on speed; the others' do not.

c = 1e-5;                                       % slope growth [1/s]; cancels out
t = (0:sampleTime_s:5000)';
distance_m = speed_mps * t;
altitude_m = speed_mps * c * t.^2 / 2;

estimate = estimateSlope(method, tuning, altitude_m, distance_m, sampleTime_s, estimator);
lag_s = t - estimate / c;
delay_s = lag_s(end);
assert(abs(lag_s(end) - lag_s(end - 500)) < 1e-3, "Estimator has not settled");
end
