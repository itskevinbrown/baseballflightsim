# baseballflightsim <img src="man/figures/logo.png" align="right" height="139" />

Physics-based flight simulation for batted baseballs and softballs. Give it an
exit velocity and launch angle and get back where the ball lands, how long it
hangs, how high it peaks, and the full flight path (optional). Built on Alan Nathan's
trajectory model: drag, Magnus force from spin, and environmental effects
(temperature, altitude, humidity, wind).

## Installation

```r
devtools::install_github("itskevinbrown/baseballflightsim", subdir = "r-pkg")
```

## Quick start

```r
library(baseballflightsim)

simulate_endpoint(exit_velo = 105, launch_angle = 28)
#>  distance  bearing hangtime max_height  x_land   y_land end_speed descent_angle bbe_id
#> 423.6869 6.147453 5.597693   96.07426 45.3716 421.2506  55.66716      48.28955      1
```

If you'd like the entire trajectory, not just the landing `simulate_trajectory()` returns
the ball's position every 0.01 s:

```r
traj <- simulate_trajectory(exit_velo = 105, launch_angle = 28)

library(ggplot2)

traj %>%
  ggplot(aes(x = dist, y = z)) +
  geom_line() +
  coord_fixed() +
  ylab("Height (ft)") +
  xlab("Distance (ft)")
```

## Two functions

| Function | Use it when you want… |
|---|---|
| `simulate_endpoint()` | the outcome — distance, hang time, landing spot. Faster. |
| `simulate_trajectory()` | the full path — position and velocity at every timestep. |

Both are fully vectorized: Pass a vector per parameter and get one row (or
one stacked path) back per input.

Switch to softball with one argument:

```r
simulate_endpoint(exit_velo = 80, launch_angle = 25, ball = "softball")
```

## Parameters

| Parameter | Default | Description |
|---|---|---|
| `exit_velo` | — | Exit velocity, mph |
| `launch_angle` | — | Launch angle, degrees above horizontal |
| `spray_angle` | `0` | Direction, degrees (0 = center field, +left, −right) |
| `handedness` | `"R"` | `"R"` or `"L"` |
| `temp_f` | `70` | Temperature, °F |
| `elev_ft` | `15` | Elevation, ft |
| `relative_humidity` | `50` | 0–100 |
| `wind_velo` | `0` | Wind speed, mph |
| `wind_direction` | `0` | Direction wind blows *toward*, same convention as `spray_angle` |
| `mass_oz` | `NULL` | Ball mass, oz. `NULL` uses the `ball` preset |
| `circumference_in` | `NULL` | Ball circumference, in. `NULL` uses the `ball` preset |
| `ball` | `"baseball"` | `"baseball"` (5.125 oz, 9.125 in) or `"softball"` (6.625 oz, 12.0625 in) — sets mass/circumference presets |
| `bbe_id` | row number | Row key linking `simulate_trajectory()` output back to inputs, and to `simulate_endpoint()` via a join |

Full parameter and return-value documentation: `?simulate_endpoint`,
`?simulate_trajectory`.

## Physics model

Implements Alan Nathan's trajectory model — air density from temperature,
humidity, and elevation; a speed- and spin-dependent drag coefficient; Magnus
force from backspin and sidespin; Euler integration at a fixed 0.01 s step,
with the final step interpolated to the exact landing point.

## References

Nathan, A.M. (2007). *The effect of spin on the flight of a baseball.*
<https://baseball.physics.illinois.edu/AJPFeb08.pdf>

Nathan, A.M. (2017). *Trajectory Calculator 3D Version.*
<https://baseball.physics.illinois.edu/trajectory-calculator-new3D.html>

## License

MIT © Kevin Brown