# Estimating road slope from noisy GPS altitude

How accurately, and how quickly, can a bike computer estimate road slope from GPS altitude? This project compares three filters on two rides where the true slope is known, and then tests a slope map learned from earlier rides on the same route. The chosen filter is meant for the [ESP32 Smart Bike Computer](https://github.com/Yedidya-y/Bike_Computer_V1).

**Status:** work in progress. GPS noise was measured with a phone, not yet with the GPS module of the bike computer.

**Design requirement:** the displayed slope should lag the road by about 5 seconds.

## The problem

Slope is the derivative of altitude, so small altitude errors become large slope errors, especially at low speed. Stronger filtering removes more noise but makes the estimate react later.

![Simulated altitude and unfiltered slope](results/1_problem.png)

![Spectrum of slope and noise](results/2_spectrum.png)

The noise occupies the same frequencies as the slope itself, so no linear filter can separate them completely.

## Rides

- **Synthetic:** constant speed and a few constant slopes.
- **Recorded:** 26.9 km of a real ride, with its real speed. The recorded altitude, smoothed over about 100 m, is defined as the true altitude, and simulated GPS noise with the measured properties is added to it.

![Recorded ride](results/3_recorded_ride.png)

## Method

| Estimator | Tuning value |
| --- | --- |
| Moving average, then difference | Window length |
| Second-order Butterworth low-pass, then difference | Cutoff frequency |
| Kalman filter with altitude and slope as states | Expected rate of slope change |

- Slope is climb divided by distance. Both pass through the same filter, so a change of speed does not distort the ratio.
- Every filter uses only past and present samples, as it must on the ESP32.
- All filters see the same 200 noise realizations.
- **Error** is the RMS difference from the true slope, including the effect of delay.
- **Delay** is the group delay at zero frequency, at the median speed of the ride.

### Slope map learned from earlier rides

On a route that was already ridden, the slope does not have to be computed live:

1. During every ride, store altitude against distance along the route.
2. After the ride, average the stored rides and smooth the altitude over 400 m. The whole ride is known by then, so the smoothing uses the road on both sides of every point and adds no delay.
3. On the next ride, read the slope from the map by position.

The map is tested on the recorded ride. Every earlier ride gets its own simulated altitude noise, and its position along the route has an error of 5 m (standard deviation). The position error is an assumption, not a measurement.

## Measuring the GPS noise

The altitude error was measured on a 23-minute walk with a phone (Samsung Galaxy A57), logging NMEA with [GPSTest](https://github.com/barbeau/gpstest). There was no reference altitude. Instead, the analysis uses places that were passed twice: the road altitude is the same both times, so the difference between the two readings contains only GPS error.

![Measured altitude error](results/6_measured_noise.png)

| Noise property | Fitted value | 5-95% range |
| --- | --- | --- |
| Standard deviation | 2.0 m | 0.7-3.5 m |
| Correlation time | 54 s | 6-330 s |
| Smoothing time | 5 s | 1-21 s |

- The ranges are wide, because one walk contains few independent revisits (87 points). They come from repeating the analysis on 200 simulated walks.
- My first assumption included 0.5 m of white noise. The measurement shows much less fast noise, which suggests that the receiver already smooths its output.
- The first 3 minutes were left out, because the altitude was still converging.
- Recording a phone that stands still does not work: after about 80 seconds its altitude froze at one value, although 17-23 satellites were in use. The altitude reported by the phone's browser was constant as well.

## Results

![Error against delay](results/4_tradeoff.png)

Recorded ride, at a delay of about 5 s:

| Estimator | Tuning | Delay | RMS slope error | 5-95% range |
| --- | --- | --- | --- | --- |
| Moving average | 10 samples | 5.0 s | 3.2% | 1.9-4.3% |
| Butterworth | 0.052 Hz | 4.8 s | 3.4% | 2.0-4.6% |
| Kalman | 0.042 | 5.2 s | 3.1% | 1.7-4.2% |

The range covers the uncertainty of the noise measurement. For comparison, unfiltered differences give 4.2%, and always showing a slope of 0% gives 4.9%.

![Part of the recorded ride, at similar delay](results/5_examples.png)

All values are in [results/results.csv](results/results.csv) and [results/requirement.csv](results/requirement.csv).

### Slope map

![Error of the slope map, and part of the recorded ride](results/7_slope_map.png)

Recorded ride, simulated noise:

| Earlier rides on the route | Delay | RMS slope error | 5-95% range |
| --- | --- | --- | --- |
| None (moving average) | 5.0 s | 3.2% | 1.9-4.3% |
| 1 | none | 1.2% | 0.9-1.6% |
| 2 | none | 1.0% | 0.8-1.2% |
| 4 | none | 0.9% | 0.8-1.0% |
| 8 | none | 0.9% | 0.8-0.9% |

Most of the improvement comes from smoothing after the ride, which needs only one earlier ride. With more rides the error approaches about 0.8%, because the 400 m window also smooths the road itself. With 4 or 8 rides a shorter window is better: [results/slope_map_sweep.csv](results/slope_map_sweep.csv) has the error for every window.

## Conclusions

I chose a 10-sample moving average, because it is almost as accurate as the Kalman filter and much simpler. Stronger filtering reduces the error but delays the display, and an error of about 1.8% remains even at a delay of 45 s, because the GPS error changes as slowly as the slope itself.

A more complex filter is therefore not the solution, but memory helps. On a route that was already ridden once, the slope map lowers the simulated error from 3.2% to 1.2% and has no delay. On a new route the moving average is still needed, and there a barometric pressure sensor is the next thing to test.

## Limitations

- The noise comes from one walk with a phone. The GPS module on the bike may behave differently, also because of the higher speed.
- Smoothing inside the receiver probably delays the altitude as well. That delay is not included in the results, so the real delay would be longer.
- Distance travelled is known without error. On the bike it would come from the wheel sensor.
- The reference slope of the recorded ride is realistic, but it is not a survey of the road.
- The Kalman filter treats the altitude error as white noise, which does not match the measurement.
- The slope map results come from simulation. They assume that the GPS errors of different rides are independent. An error that repeats at the same place on every ride would not average out.
- The slope map also needs the bike computer to recognize the route and the position on it, which is not part of this project.

## Running it

Requires MATLAB (developed on R2025b). No toolboxes are needed.

```matlab
runtests('tests')    % checks against analytical results
run_experiment       % writes the table and figures to results/
```

All parameters are in `config.m`. To use another ride, convert its GPX file with `tools/anonymizeGpx.m`. It keeps only time, distance and relative altitude, and trims both ends. The GPX file itself should stay out of the repository.

To measure noise on another walk, record NMEA with GPSTest on a route that passes the same places twice, and run `analyze_walk('gnss_log_....txt')`. The log contains exact positions, so it should also stay out of the repository. Only statistics without positions are saved.

## Next steps

- [x] Choose a filter and tuning, and explain the choice
- [x] Test a slope map learned from earlier rides, in simulation
- [ ] Test the slope map on real repeated rides
- [ ] Repeat the noise measurement with the GPS module of the bike computer
- [ ] Compare with a barometric pressure sensor
- [ ] Implement the chosen method on the ESP32

## License

[MIT](LICENSE)
