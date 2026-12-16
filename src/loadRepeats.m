function sections = loadRepeats(csvFile, pauseGap_s, sampleTime_s)
%LOADREPEATS Repeated rides on one route, as evenly sampled sections.
%   The file has one row per recorded point:
%     ride, section   a section is an unbroken part of the ride on the route
%     ridden_m        distance travelled by the bike
%     route_m         position along the route, shared by all rides
%     altitude_m      recorded altitude, not smoothed
%   Stops are removed in the same way as in loadRide.

raw = readtable(csvFile);
[~, ~, group] = unique(raw(:, ["ride", "section"]), 'rows');
sections = struct('ride', {}, 'ridden_m', {}, 'route_m', {}, 'altitude_m', {});
for g = 1:max(group)
    part = raw(group == g, :);
    step_s = diff(part.time_s);
    step_m = diff(part.ridden_m);
    assert(all(step_s > 0) && all(step_m > 0), "Time and distance must increase");
    stopped = step_s > pauseGap_s;
    step_s(stopped) = step_m(stopped) / median(step_m ./ step_s);
    time_s = [0; cumsum(step_s)];
    even_s = (0:sampleTime_s:time_s(end))';
    sections(g).ride       = part.ride(1);
    sections(g).ridden_m   = interp1(time_s, part.ridden_m, even_s);
    sections(g).route_m    = interp1(time_s, part.route_m, even_s);
    sections(g).altitude_m = interp1(time_s, part.altitude_m, even_s);
end
end