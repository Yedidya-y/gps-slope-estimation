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

% ---- GPS altitude noise (measured on a walk with analyze_walk.m) -----------
cfg.noise.std_m             = 1.96;
cfg.noise.correlationTime_s = 54.2;
cfg.noise.smoothingTime_s   = 5.19;

% ---- Walk that measures the noise (analyze_walk.m) -------------------------
cfg.walk.skip_s          = 180;   % receiver convergence
cfg.walk.maxGap_s        = 40;
cfg.walk.minSeparation_s = 120;   % time between two passes
cfg.walk.radius_m        = 3;     % largest distance between two passes
cfg.walk.paceRatio       = 1.5;   % passes must cover a stretch at similar pace
cfg.walk.minPairs        = 30;
cfg.walk.lags_s          = [1:6, 8, 10, 12, 15, 20, 25, 30, 40, 50, 60];
cfg.walk.numRefits       = 200;   % simulated walks for the uncertainty
% ---- Estimators: tuning values to sweep -----------------------------------
cfg.movingAverage.window_samples = [2:2:40, 45:5:130];
cfg.butterworth.cutoff_Hz        = logspace(log10(0.004), log10(0.15), 25);
% Expected slope change, as the standard deviation after 1 s (slope as a ratio)
cfg.kalman.slopeWalk_perSqrtS    = logspace(-3.5, -0.5, 25);
cfg.kalman.measurementStd_m      = cfg.noise.std_m;
cfg.kalman.initialSlopeStd       = 0.1;

% ---- Slope map learned from earlier rides on the same route ------------------
cfg.map.grid_m          = 2;
cfg.map.window_m        = [100 150 200 300 400 600 800 1200];    % smoothing windows to sweep
cfg.map.chosenWindow_m  = 400;    % close to the lowest error for 1 to 4 rides
cfg.map.numRides        = [1 2 4 8];
cfg.map.numTrials       = 50;
cfg.map.noiseCaseTrials = 10;     % trials for each possible set of noise values
% Position error along the route: ASSUMED, not measured. Same form as the altitude noise.
cfg.map.position.std_m             = 5;
cfg.map.position.correlationTime_s = cfg.noise.correlationTime_s;
cfg.map.position.smoothingTime_s   = cfg.noise.smoothingTime_s;

% ---- Real repeated rides on one route (analyze_repeats.m) --------------------
cfg.repeats.numRides          = [1 2 4];   % earlier rides in the map
cfg.repeats.minReferenceRides = 4;         % rides averaged into the reference, at least
cfg.repeats.numDraws          = 20;        % random choices of the earlier rides
cfg.repeats.numResamples      = 2000;      % for the uncertainty over rides
cfg.repeats.exampleRide       = 19;
cfg.repeats.exampleRoute_m    = [14000, 18000];   % part of the route to plot

% Distance per step is never taken as less than this speed, to avoid dividing by
% almost zero. Slower samples are also left out of the error.
cfg.minSpeed_mps = 1;

% ---- Evaluation -----------------------------------------------------------
cfg.numTrials         = 200;   % noise realizations, shared by all estimators
cfg.randomSeed        = 1;
cfg.evaluationStart_s = 30;    % skip filter start-up
cfg.requiredDelay_s   = 5;     % design requirement; example outputs are compared here
cfg.noiseCaseTrials   = 20;    % trials for each possible set of noise values
cfg.exampleWindow_s   = [1000, 2000];   % part of the recorded ride to plot
end
