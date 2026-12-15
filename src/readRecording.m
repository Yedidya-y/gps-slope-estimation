function recording = readRecording(file)
%READRECORDING Altitude over time from a stationary recording.
%   .csv  written by recorder/PhoneRecorder.java
%   .txt  GPSTest log with NMEA lines

[~, ~, extension] = fileparts(file);
switch lower(extension)
    case '.csv'
        raw = readtable(file);
        raw = raw(~isnan(raw.altitude_m), :);               % samples without altitude
        assert(height(raw) > 1, "The recording contains no altitude");
        raw = raw([true; diff(raw.time_s) > 0], :);         % the same fix reported twice
        recording.time_s = raw.time_s - raw.time_s(1);
        recording.altitude_m = raw.altitude_m;
        assert(all(diff(recording.time_s) > 0), "Time must increase");
    case '.txt'
        recording = readNmeaAltitude(file);
    otherwise
        error("Unknown recording type: %s", extension);
end
end
