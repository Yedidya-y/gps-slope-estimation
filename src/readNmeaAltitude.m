function recording = readNmeaAltitude(logFile)
%READNMEAALTITUDE Altitude over time from the NMEA lines of a GPSTest log.
%   Uses GGA sentences, written by the app as  NMEA,$GPGGA,...*CS,timeMillis
%   Coordinates in the file are not returned.

text = fileread(logFile);
lines = regexp(text, '\$(\w\wGGA),([^*\r\n]*)\*', 'tokens');
assert(~isempty(lines), "No GGA sentences found. Is NMEA file output switched on in GPSTest?");
lines = vertcat(lines{:});

% Some phones report one GGA per satellite system; keep the most common one.
talkers = categorical(lines(:, 1));
lines = lines(talkers == mode(talkers), 2);

time_s = nan(numel(lines), 1);
altitude_m = nan(numel(lines), 1);
for i = 1:numel(lines)
    % 1 time hhmmss, 2-5 position, 6 fix quality, 7 satellites, 8 HDOP, 9 altitude
    f = strsplit(lines{i}, ',', 'CollapseDelimiters', false);
    if numel(f) < 9 || isempty(f{6}) || f{6} == '0' || isempty(f{9}), continue, end   % no fix
    t = f{1};
    time_s(i) = 3600 * str2double(t(1:2)) + 60 * str2double(t(3:4)) + str2double(t(5:end));
    altitude_m(i) = str2double(f{9});
end
hasFix = ~isnan(altitude_m);
assert(nnz(hasFix) > 1, "The recording has no position fix");
time_s = time_s(hasFix);
altitude_m = altitude_m(hasFix);

time_s = time_s + 86400 * cumsum([0; diff(time_s) < -43200]);   % recording past midnight UTC
isNew = [true; diff(time_s) > 0];                               % repeated sentences
recording.time_s = time_s(isNew) - time_s(1);
recording.altitude_m = altitude_m(isNew);
assert(all(diff(recording.time_s) > 0), "Time must increase");
end
