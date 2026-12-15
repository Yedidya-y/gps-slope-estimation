function slope = kalmanSlope(altitude_m, slopeWalk_perSqrtS, distance_m, sampleTime_s, kalman)
%KALMANSLOPE Two-state Kalman filter: x = [altitude; slope].
%   Model:  altitude' = speed * slope,  slope' = white noise of intensity q^2
%   The speed of each step comes from the measured distance.
%   Measurement: altitude + white noise. Real GPS drift is NOT white, so the
%   measurement model is only approximate.

T = sampleTime_s;
q = slopeWalk_perSqrtS;
H = [1, 0];
R = kalman.measurementStd_m^2;

[numSamples, numTrials] = size(altitude_m);
x = [altitude_m(1, :); zeros(1, numTrials)];
P = diag([R, kalman.initialSlopeStd^2]);
slope = zeros(numSamples, numTrials);

for k = 2:numSamples
    d = distance_m(k) - distance_m(k - 1);                 % distance in this step
    F = [1, d; 0, 1];
    Q = q^2 * T * [d^2 / 3, d / 2; d / 2, 1];              % exact for constant speed within a step
    % Predict
    x = F * x;
    P = F * P * F' + Q;
    % Update
    K = P * H' / (H * P * H' + R);
    x = x + K * (altitude_m(k, :) - H * x);
    A = eye(2) - K * H;
    P = A * P * A' + K * R * K';                           % Joseph form stays symmetric
    slope(k, :) = x(2, :);
end
end
