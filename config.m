function cfg = config()
%CONFIG All experiment parameters in one place. Units are in the field names.

cfg.sampleTime_s = 1;       % GPS module output period

% ---- Synthetic ride -------------------------------------------------------
cfg.speed_mps    = 5;       % constant; on the bike it comes from the wheel sensor
% Each row: duration [s], road slope [%]
cfg.rideSegments = [ 60   0
                    120   6
                     60   0
                     90  -5
                     60   2
                     60   8
                     60   0];

% ---- Recorded ride (made with tools/anonymizeGpx.m) ------------------------
cfg.recorded.file              = 'ride.csv';
cfg.recorded.pauseGap_s        = 30;    % longer gaps between points are stops
cfg.recorded.referenceWindow_m = 100;   % smoothing window that defines the reference slope

% ---- GPS altitude noise (ASSUMED, not measured) ---------------------------
% Replace with values from a recording of the GPS module standing still.
cfg.noise.whiteStd_m          = 0.5;   % independent from sample to sample
cfg.noise.driftStd_m          = 2.0;   % slow drift, first-order Gauss-Markov
cfg.noise.driftTimeConstant_s = 60;

% ---- Stationary recording (analyze_recording.m) -----------------------------
cfg.recording.minDuration_s = 1800;
cfg.recording.maxGap_s      = 5;
cfg.recording.maxLag_s      = 300;    % longest interval used in the noise fit
cfg.recording.numRefits     = 100;    % simulated recordings for the uncertainty

% ---- Estimators: tuning values to sweep -----------------------------------
cfg.movingAverage.window_samples = [2:2:40, 45:5:130];
cfg.butterworth.cutoff_Hz        = logspace(log10(0.004), log10(0.15), 25);
% Expected slope change, as the standard deviation after 1 s (slope as a ratio)
cfg.kalman.slopeWalk_perSqrtS    = logspace(-3.5, -0.5, 25);
cfg.kalman.measurementStd_m      = hypot(cfg.noise.whiteStd_m, cfg.noise.driftStd_m);
cfg.kalman.initialSlopeStd       = 0.1;

% Distance per step is never taken as less than this speed, to avoid dividing by
% almost zero. Slower samples are also left out of the error.
cfg.minSpeed_mps = 1;

% ---- Evaluation -----------------------------------------------------------
cfg.numTrials         = 200;   % noise realizations, shared by all estimators
cfg.randomSeed        = 1;
cfg.evaluationStart_s = 30;    % skip filter start-up
cfg.exampleDelay_s    = 5;     % design requirement; example outputs are compared here
cfg.exampleWindow_s   = [1000, 2000];   % part of the recorded ride to plot
end
